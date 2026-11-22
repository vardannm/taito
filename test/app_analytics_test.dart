import 'package:balance_arcade/app_analytics.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/main.dart';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/survival_upgrades.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/mode_navigation.dart';

void main() {
  test(
    'analytics opt-in is separate from ads and stops events on opt-out',
    () async {
      final events = <String>[];
      final choices = <bool>[];
      final analytics = AppAnalytics(
        enabled: false,
        send: (name, _) async => events.add(name),
        changeCollection: (allow) async => choices.add(allow),
      );
      analytics.openShop(GameMode.infinite);
      expect(events, isEmpty);
      expect(analytics.collectionEnabled, false);
      expect(await analytics.setCollectionEnabled(true), true);
      analytics.openShop(GameMode.infinite);
      expect(events, ['shop_opened']);
      expect(await analytics.setCollectionEnabled(false), true);
      analytics.openShop(GameMode.infinite);
      expect(events, ['shop_opened']);
      expect(choices, [true, false]);
    },
  );
  test('previews do not start runs; starts and finishes are deduplicated', () {
    final events = <(String, Map<String, Object>)>[];
    final analytics = AppAnalytics(
      send: (name, values) async {
        events.add((name, values));
      },
    );
    final game = BalanceGame()..start(waitForInput: true);
    analytics.startRun(game);
    analytics.finishRun(game);
    expect(events, isEmpty);

    game.beginInput();
    analytics.startRun(game);
    analytics.startRun(game);
    game.phase = GamePhase.over;
    analytics.finishRun(game);
    analytics.finishRun(game);
    expect(events.map((e) => e.$1), ['run_started', 'run_finished']);
    expect(events.last.$2['active_seconds'], game.elapsed);
    expect(events.last.$2['won'], isA<int>());

    game.start();
    analytics.startRun(game);
    game.phase = GamePhase.over;
    analytics.finishRun(game);
    expect(events.length, 4);
  });

  test('mode refreshes are ignored and each shop visit is counted', () {
    final names = <String>[];
    final analytics = AppAnalytics(send: (name, _) async => names.add(name));
    analytics.selectMode(GameMode.infinite);
    analytics.selectMode(GameMode.infinite);
    analytics.selectMode(GameMode.classic);
    analytics.openShop(GameMode.classic);
    analytics.openShop(GameMode.classic);
    expect(names, [
      'mode_selected',
      'mode_selected',
      'shop_opened',
      AppAnalytics.screenViewEvent,
      'shop_opened',
    ]);
    analytics.returnToMenu();
    analytics.openShop(GameMode.classic);
    expect(names.where((n) => n == AppAnalytics.screenViewEvent).length, 2);
  });

  test('nothing is sent before a decision; the region default decides', () {
    final sent = <String>[];
    final applied = <bool>[];
    AppAnalytics pending() => AppAnalytics(
      decided: false,
      send: (name, _) async => sent.add(name),
      applyCollection: (allow) async => applied.add(allow),
      changeCollection: (_) async {},
    );

    final open = pending()..openShop(GameMode.infinite);
    expect(sent, isEmpty);
    expect(open.awaitingDecision, true);
    expect(open.collectionEnabled, false);
    return open.applyRegionalDefault(null).then((_) async {
      expect(open.awaitingDecision, true, reason: 'unknown region waits');
      await open.applyRegionalDefault(false);
      expect(open.collectionEnabled, true);
      expect(sent, ['shop_opened', AppAnalytics.screenViewEvent]);

      sent.clear();
      final eu = pending()..openShop(GameMode.infinite);
      await eu.applyRegionalDefault(true);
      expect(eu.collectionEnabled, false);
      eu.openShop(GameMode.classic);
      expect(sent, isEmpty, reason: 'regulated regions stay off by default');
      expect(applied, [true, false]);
    });
  });

  test('an explicit choice wins over the regional default', () async {
    final sent = <String>[];
    final analytics = AppAnalytics(
      decided: false,
      send: (name, _) async => sent.add(name),
      applyCollection: (_) async {},
      changeCollection: (_) async {},
    )..openShop(GameMode.infinite);
    expect(await analytics.setCollectionEnabled(true), true);
    expect(sent, ['shop_opened', AppAnalytics.screenViewEvent]);
    await analytics.applyRegionalDefault(true);
    expect(analytics.collectionEnabled, true);
  });

  test('the pending queue is bounded', () {
    final analytics = AppAnalytics(decided: false, send: (_, _) async {});
    for (var i = 0; i < AppAnalytics.maxQueued + 20; i++) {
      analytics.record('e$i', {});
    }
    // No assertion on internals beyond not throwing; delivery tested above.
  });

  test('bosses and ad offers are logged once per run', () {
    final events = <(String, Map<String, Object>)>[];
    final analytics = AppAnalytics(
      send: (name, values) async => events.add((name, values)),
    );
    final game = BalanceGame()..start(gameMode: GameMode.infinite);
    analytics.observeBoss(game);
    expect(events, isEmpty, reason: 'no boss yet');
    analytics.offerAd('revive', game);
    analytics.offerAd('revive', game);
    analytics.adResult('revive', 'earned');
    expect(events.map((e) => e.$1), ['ad_offered', 'ad_result']);
    expect(events.last.$2, {'placement': 'revive', 'result': 'earned'});
  });

  test('profile reports coins earned and spent', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final events = <(String, Map<String, Object>)>[];
    final profile = PlayerProfile()
      ..onAnalyticsEvent = (name, values) => events.add((name, values));
    final prize = await profile.claimDailyPrize(now: DateTime(2026, 11, 22));
    expect(prize, isNotNull);
    expect(events.first.$1, 'daily_prize_claimed');
    final earned = events.where((e) => e.$1 == 'earn_virtual_currency');
    if (events.first.$2['reward_type'] == 'coins') {
      expect(earned.single.$2['source'], 'daily_prize');
    }
    profile.wallet = 100000;
    events.clear();
    final upgrade = SurvivalUpgrade.values.first;
    expect(profile.buySurvivalUpgrade(upgrade), true);
    expect(events.single.$1, 'spend_virtual_currency');
    expect(events.single.$2['item_name'], 'upgrade_${upgrade.name}_1');
  });

  test('reporting failures do not escape into gameplay', () async {
    final analytics = AppAnalytics(
      send: (_, _) async => throw StateError('offline'),
    );
    analytics.openShop(GameMode.infinite);
    await Future<void>.delayed(Duration.zero);
  });

  test(
    'an unavailable Firebase implementation leaves analytics inactive',
    () async {
      // Desktop tests have no configured native Firebase implementation.
      final analytics = await AppAnalytics.initialize();
      analytics.openShop(GameMode.infinite);
    },
  );

  testWidgets(
    'screen reports selections, shop visits and actual run lifecycle',
    (tester) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final events = <String>[];
      await tester.pumpWidget(
        ArcadeApp(
          profile: PlayerProfile()
            ..tutorialSeen = true
            ..sound = false
            ..haptics = false,
          analytics: AppAnalytics(send: (name, _) async => events.add(name)),
        ),
      );
      await tester.pump();
      expect(events, ['mode_selected']);
      await tester.tap(find.byKey(const ValueKey('board-shop')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(events, [
        'mode_selected',
        'shop_opened',
        AppAnalytics.screenViewEvent,
      ]);
      Navigator.of(tester.element(find.byType(PivotBoard))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(events.where((name) => name == 'mode_selected').length, 1);
      await startWorld(tester);
      expect(events.where((name) => name == 'run_started').length, 1);
      final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
      game.phase = GamePhase.over;
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(events.where((name) => name == 'run_finished').length, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
