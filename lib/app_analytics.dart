import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'game.dart';

typedef AnalyticsSender =
    Future<void> Function(String name, Map<String, Object> parameters);

/// Optional reporting: analytics failures must never interrupt a game.
///
/// Collection starts only after a decision: the player's own choice in
/// Options, or a regional default once the ad consent check (UMP) knows
/// whether privacy rules apply. Where they do (EEA, UK and similar), analytics
/// stays off unless the player switches it on. Events raised before the
/// decision wait in a small queue and are sent or dropped with it.
class AppAnalytics {
  AppAnalytics({
    AnalyticsSender? send,
    bool enabled = true,
    bool decided = true,
    Future<void> Function(bool)? changeCollection,
    Future<void> Function(bool)? applyCollection,
  }) : _send = send,
       _enabled = decided && enabled,
       _decided = decided,
       _changeCollection = changeCollection,
       _applyCollection = applyCollection;

  /// Name logged through Firebase's screen API rather than as a custom event.
  static const screenViewEvent = 'screen_view';
  static const maxQueued = 100;

  final AnalyticsSender? _send;

  /// Applies and remembers the player's explicit choice.
  final Future<void> Function(bool)? _changeCollection;

  /// Applies a regional default without recording it as the player's choice.
  final Future<void> Function(bool)? _applyCollection;
  bool _enabled;
  bool _decided;
  bool get collectionEnabled => _enabled && _send != null;

  /// True until the player or the regional default has decided.
  bool get awaitingDecision => !_decided;
  bool _changing = false;
  final _queue = <(String, Map<String, Object>)>[];

  Future<bool> setCollectionEnabled(bool enabled) async {
    if (_changing || _changeCollection == null) return false;
    _changing = true;
    if (!enabled) _enabled = false;
    try {
      await _changeCollection(enabled);
      _enabled = enabled;
      _settle();
      return true;
    } catch (_) {
      return false;
    } finally {
      _changing = false;
    }
  }

  /// [regulated] is whether privacy rules require consent for this player, or
  /// null while unknown (for example offline). An explicit choice always wins.
  Future<void> applyRegionalDefault(bool? regulated) async {
    if (_decided || regulated == null || _changing) return;
    final allow = !regulated;
    _changing = true;
    try {
      await _applyCollection?.call(allow);
      if (_decided) return; // the player chose meanwhile
      _enabled = allow;
      _settle();
    } catch (_) {
      // Stay undecided: nothing is collected without a decision.
    } finally {
      _changing = false;
    }
  }

  void _settle() {
    _decided = true;
    final pending = List.of(_queue);
    _queue.clear();
    if (!_enabled) return;
    for (final (name, parameters) in pending) {
      unawaited(_deliver(name, parameters));
    }
  }

  static const _choiceKey = 'analytics_choice';

  int? _startedRun, _finishedRun;
  GameMode? _selectedMode;
  final _bossesSeen = <(int, int)>{};
  final _adsOffered = <(String, int)>{};
  String? _lastScreen;

  static Future<AppAnalytics> initialize() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final analytics = FirebaseAnalytics.instance;
      final preferences = SharedPreferencesAsync();
      // Older builds saved 'analytics_opt_in' on every launch, so only its
      // false value is a real choice: the player switched analytics off.
      final legacyOff = await preferences.getBool('analytics_opt_in') == false;
      final choice =
          await preferences.getBool(_choiceKey) ?? (legacyOff ? false : null);
      Future<void> apply(bool allow) async {
        await analytics.setConsent(
          analyticsStorageConsentGranted: allow,
          adStorageConsentGranted: false,
          adUserDataConsentGranted: false,
          adPersonalizationSignalsConsentGranted: false,
        );
        await analytics.setAnalyticsCollectionEnabled(allow);
      }

      Future<void> choose(bool allow) async {
        await apply(allow);
        await preferences.setBool(_choiceKey, allow);
      }

      await apply(choice ?? false);
      return AppAnalytics(
        enabled: choice ?? false,
        decided: choice != null,
        changeCollection: choose,
        applyCollection: apply,
        send: (name, parameters) => name == screenViewEvent
            ? analytics.logScreenView(
                screenName: parameters['screen_name'] as String?,
                screenClass: parameters['screen_class'] as String?,
              )
            : analytics.logEvent(name: name, parameters: parameters),
      );
    } catch (error) {
      debugPrint('Analytics unavailable: $error');
      return AppAnalytics();
    }
  }

  void selectMode(GameMode mode) {
    if (_selectedMode == mode) return;
    _selectedMode = mode;
    record('mode_selected', {'mode': mode.name});
  }

  void startRun(BalanceGame game) {
    if (!game.started ||
        game.waitingForInput ||
        _startedRun == game.runSerial) {
      return;
    }
    _startedRun = game.runSerial;
    record('run_started', _runParameters(game));
  }

  void finishRun(BalanceGame game) {
    if (!game.finished ||
        _startedRun != game.runSerial ||
        _finishedRun == game.runSerial) {
      return;
    }
    _finishedRun = game.runSerial;
    record('run_finished', {
      ..._runParameters(game),
      'won': game.won ? 1 : 0,
      'score': game.score,
      'active_seconds': game.elapsed,
      'coins': game.coinsCollected,
      if (game.infinite) ...{
        'metres': game.metres.round(),
        'bosses': game.bossesEncountered,
        'during_boss': game.boss != null ? 1 : 0,
        if (game.boss case final boss?) 'boss': boss.kind.name,
      },
      if (game.merging) 'merge_highest': game.mergeRun.highest,
    });
  }

  /// Call every frame; logs each boss once when it appears in a run.
  void observeBoss(BalanceGame game) {
    final boss = game.boss;
    if (boss == null || !game.infinite) return;
    if (!_bossesSeen.add((game.runSerial, game.bossesEncountered))) return;
    record('boss_encounter', {
      'boss': boss.kind.name,
      'index': game.bossesEncountered,
      'metres': game.metres.round(),
      'score': game.score,
    });
  }

  /// A rewarded ad offer the player can see; once per run and placement.
  void offerAd(String placement, BalanceGame game) {
    if (!_adsOffered.add((placement, game.runSerial))) return;
    record('ad_offered', {'placement': placement, 'mode': game.mode.name});
  }

  /// [result] is earned, dismissed or unavailable.
  void adResult(String placement, String result) =>
      record('ad_result', {'placement': placement, 'result': result});

  void openShop(GameMode mode) {
    record('shop_opened', {'mode': mode.name});
    screen('shop');
  }

  /// Menu pages and sheets; repeated views of the same screen are logged once.
  void screen(String name) {
    if (_lastScreen == name) return;
    _lastScreen = name;
    record(screenViewEvent, {'screen_name': name, 'screen_class': name});
  }

  /// The board or main menu is showing again, so the next page counts anew.
  void returnToMenu() => _lastScreen = null;

  Map<String, Object> _runParameters(BalanceGame game) => {
    'mode': game.mode.name,
    if (game.winterChallenge) 'seasonal_event': 'winter_arcade_2026',
    'control': game.controlMode.name,
    'level': game.level,
  };

  void record(String name, Map<String, Object> parameters) {
    if (!_decided) {
      if (_queue.length < maxQueued) _queue.add((name, parameters));
      return;
    }
    if (!_enabled) return;
    unawaited(_deliver(name, parameters));
  }

  Future<void> _deliver(String name, Map<String, Object> parameters) async {
    try {
      await _send?.call(name, parameters);
    } catch (error) {
      debugPrint('Analytics event $name failed: $error');
    }
  }
}
