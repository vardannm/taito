import 'dart:math' as math;
import 'dart:convert';
import 'dart:async';
import 'ball_cosmetics.dart';
import 'control_layout.dart';
import 'platforms.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:shared_preferences/shared_preferences.dart';

import 'game.dart';
import 'enemy_sounds.dart';
import 'enemy_audio.dart';
import 'music_output.dart';
import 'adaptive_music_output.dart';
import 'infinite_music.dart';
import 'levels.dart';
import 'rewards.dart';
import 'onboarding.dart';
import 'daily_prizes.dart';
import 'winter_event.dart';
import 'reward_clock.dart';
import 'achievements.dart';
import 'survival_upgrades.dart';
import 'infinite_progress.dart';

class PlayerProfile {
  PlayerProfile({
    this.unlimitedCoins = false,
    this.rewardTime = fetchRewardTime,
    this.eventClock = DateTime.now,
    this.temporaryLevelAccess =
        !kReleaseMode &&
        const bool.fromEnvironment(
          'GILT_UNLOCK_ALL_LEVELS',
          defaultValue: false,
        ),
  });

  final bool unlimitedCoins;
  final Future<DateTime> Function() rewardTime;
  final DateTime Function() eventClock;
  DateTime get winterNow =>
      hasVerifiedRewardTime ? dailyRewardNow : eventClock().toUtc();
  bool get winterEventActive => WinterEvent.activeAt(winterNow);
  Future<bool> claimWinterGift() async {
    if (!winterEventActive || ownedBalls.contains(BallCosmetic.snowGlobe))
      return false;
    ownedBalls.add(BallCosmetic.snowGlobe);
    onAnalyticsEvent?.call('winter_gift_claimed', {'event_id': WinterEvent.id});
    await saveEconomy();
    return true;
  }

  DateTime? _verifiedRewardTime;
  final Stopwatch _rewardElapsed = Stopwatch();
  bool rewardTimeUnavailable = false;
  bool _claimingDailyPrize = false;

  DateTime get dailyRewardNow =>
      _verifiedRewardTime?.add(_rewardElapsed.elapsed) ??
      dailyPrizes.lastVisit ??
      dailyPrizes.lastClaim ??
      DateTime.utc(1970);
  bool get hasVerifiedRewardTime => _verifiedRewardTime != null;
  bool get dailyPrizeAvailable =>
      hasVerifiedRewardTime && dailyPrizes.canClaim(dailyRewardNow);

  Future<DateTime?> refreshRewardTime() async {
    try {
      final date = (await rewardTime()).toUtc();
      _verifiedRewardTime = date;
      _rewardElapsed
        ..reset()
        ..start();
      rewardTimeUnavailable = false;
      // Repair future dates saved by older versions without granting another
      // prize today or resetting the player's accumulated reward count.
      final today = DailyChallenge.day(date);
      var changed = false;
      if (dailyPrizes.lastClaim?.isAfter(today) ?? false) {
        dailyPrizes.lastClaim = today;
        changed = true;
      }
      if (dailyPrizes.lastVisit?.isAfter(today) ?? false) {
        dailyPrizes.lastVisit = today;
        changed = true;
      }
      if (dailyPrizes.recordVisit(date)) changed = true;
      if (changed) await saveEconomy();
      return date;
    } catch (_) {
      rewardTimeUnavailable = true;
      return null;
    }
  }

  /// Receives economy and progress events for analytics; null in tests.
  void Function(String name, Map<String, Object> parameters)? onAnalyticsEvent;

  /// Called after a local persistence attempt; account sync checks [available] before
  /// uploading. The game and Android saves do not depend on cloud availability.
  void Function()? onProgressSaved;

  void _earned(int coins, String source) {
    if (coins <= 0) return;
    onAnalyticsEvent?.call('earn_virtual_currency', {
      'virtual_currency_name': 'coins',
      'value': coins,
      'source': source,
    });
  }

  void _spent(int coins, String item) {
    if (coins <= 0 || unlimitedCoins) return;
    onAnalyticsEvent?.call('spend_virtual_currency', {
      'virtual_currency_name': 'coins',
      'value': coins,
      'item_name': item,
    });
  }

  // Explicit development opt-in only; normal builds enforce star unlocks.
  // Never persisted as stars or completion records.
  final bool temporaryLevelAccess;
  String get _economyKey =>
      unlimitedCoins ? 'gilt.economy.coinsTest.v1' : 'gilt.economy.v1';
  bool canAfford(int cost) => unlimitedCoins || wallet >= cost;

  /// Hint only for a purchasable improvement beyond the gear already owned.
  bool get shopUpgradeAvailable {
    // Only gear ranked above the strongest owned piece is worth suggesting;
    // a cheaper ball after buying a better one would be a downgrade.
    int strongest<T>(List<T> order, Set<T> owned) =>
        owned.map(order.indexOf).fold(0, (a, b) => a > b ? a : b);
    final ballRank = strongest(ballShopOrder, ownedBalls);
    final strongerBall = ballShopOrder
        .skip(ballRank + 1)
        .any((ball) => canAfford(ball.cost));
    final platformRank = strongest(platformShopOrder, ownedPlatforms);
    final strongerPlatform = platformShopOrder
        .skip(platformRank + 1)
        .any((platform) => canAfford(platform.cost));
    return strongerBall ||
        strongerPlatform ||
        SurvivalUpgrade.values.any(
          (upgrade) =>
              upgradeLevel(upgrade) < upgrade.maxLevel &&
              canAfford(upgrade.costAt(upgradeLevel(upgrade))),
        );
  }

  late final SharedPreferencesAsync storage = SharedPreferencesAsync();
  int best = 0, runs = 0;
  int infiniteBest = 0, infiniteRuns = 0, infiniteBestScore = 0;

  /// Most bosses outlasted in one Infinite run.
  int infiniteBestBosses = 0;

  /// Hidden opening pace. It follows the score a player reaches again and
  /// again, not one lucky run, moves one small step per run, and eases off
  /// after a streak of early falls. Nothing about it is shown to the player.
  final recentInfiniteScores = <int>[];
  double? _infiniteStartSpeed;
  int _infiniteEarlyFalls = 0;
  int? _legacyBestScore;

  /// Players who upgrade keep the opening their best score earned until ten
  /// new runs describe them; a fresh install starts with no such credit.
  int get _legacyBest => _legacyBestScore ?? infiniteBestScore;

  int get infiniteSkillScore {
    final sorted = [...recentInfiniteScores]..sort((a, b) => b.compareTo(a));
    final repeated = sorted.length >= InfiniteTuning.paceRepeatRuns
        ? sorted[InfiniteTuning.paceRepeatRuns - 1]
        : 0;
    return recentInfiniteScores.length >= InfiniteTuning.paceRecentRuns
        ? repeated
        : math.max(repeated, _legacyBest);
  }

  double get infiniteStartSpeed =>
      _infiniteStartSpeed ??
      InfiniteTuning.startingSpeedMultiplier(infiniteSkillScore);

  void recordInfinitePace(int score) {
    final skillBefore = infiniteSkillScore;
    var speed = infiniteStartSpeed;
    recentInfiniteScores.add(score);
    while (recentInfiniteScores.length > InfiniteTuning.paceRecentRuns) {
      recentInfiniteScores.removeAt(0);
    }
    final early =
        speed > 1 && score < skillBefore * InfiniteTuning.paceEarlyFallShare;
    _infiniteEarlyFalls = early ? _infiniteEarlyFalls + 1 : 0;
    if (_infiniteEarlyFalls >= InfiniteTuning.paceEarlyFallRuns) {
      _infiniteEarlyFalls = 0;
      speed -= InfiniteTuning.fastStartSpeedStep;
    } else {
      final target = InfiniteTuning.startingSpeedMultiplier(infiniteSkillScore);
      speed += (target - speed).clamp(
        -InfiniteTuning.fastStartSpeedStep,
        InfiniteTuning.fastStartSpeedStep,
      );
    }
    _infiniteStartSpeed = speed.clamp(
      1.0,
      InfiniteTuning.maxStartingSpeedMultiplier,
    );
  }

  Map<String, Object?> get infinitePacing => {
    'recent': recentInfiniteScores,
    'speed': _infiniteStartSpeed,
    'falls': _infiniteEarlyFalls,
    'legacy': _legacyBest,
  };

  void restoreInfinitePacing(Object? raw) {
    if (raw is! Map) return;
    final recent = raw['recent'];
    recentInfiniteScores
      ..clear()
      ..addAll(
        recent is List
            ? recent
                  .whereType<int>()
                  .map((v) => v.clamp(0, 1 << 30))
                  .take(InfiniteTuning.paceRecentRuns)
            : const <int>[],
      );
    final speed = raw['speed'];
    _infiniteStartSpeed = speed is num
        ? speed.toDouble().clamp(1.0, InfiniteTuning.maxStartingSpeedMultiplier)
        : null;
    final falls = raw['falls'];
    _infiniteEarlyFalls = falls is int ? falls.clamp(0, 9) : 0;
    final legacy = raw['legacy'];
    _legacyBestScore = legacy is int ? legacy.clamp(0, 1 << 30) : 0;
  }

  void applyInfiniteStart(BalanceGame game, {bool tutorial = false}) {
    final speed = tutorial ? 1.0 : infiniteStartSpeed;
    game.infiniteStartingPace = speed;
    game.infiniteStartingSpeedMultiplier = speed;
  }

  int wallet = 0;
  final survivalUpgrades = <SurvivalUpgrade, int>{};
  int upgradeLevel(SurvivalUpgrade upgrade) => survivalUpgrades[upgrade] ?? 0;
  double get magnetDuration =>
      SurvivalUpgrade.magnet.valueAt(upgradeLevel(SurvivalUpgrade.magnet));
  double get shieldDuration =>
      SurvivalUpgrade.shield.valueAt(upgradeLevel(SurvivalUpgrade.shield));
  int get startingHearts => SurvivalUpgrade.hearts
      .valueAt(upgradeLevel(SurvivalUpgrade.hearts))
      .toInt();

  bool buySurvivalUpgrade(SurvivalUpgrade upgrade) {
    final level = upgradeLevel(upgrade);
    if (level >= upgrade.maxLevel || !canAfford(upgrade.costAt(level)))
      return false;
    if (!unlimitedCoins) wallet -= upgrade.costAt(level);
    _spent(upgrade.costAt(level), 'upgrade_${upgrade.name}_${level + 1}');
    survivalUpgrades[upgrade] = level + 1;
    unawaited(saveEconomy());
    return true;
  }

  void applySurvivalUpgrades(BalanceGame game) {
    game.infiniteMaxLives = startingHearts;
    game.shieldDuration = shieldDuration;
    game.magnetDuration = magnetDuration;
  }

  DailyPrizes dailyPrizes = DailyPrizes();
  final _claimedAchievements = <Achievement>{};

  bool achievementClaimed(Achievement achievement) =>
      _claimedAchievements.contains(achievement);

  Set<Achievement> get claimedAchievements =>
      Set.unmodifiable(_claimedAchievements);

  /// Restores claim history with a backup, so its rewards are not paid twice.
  void replaceClaimedAchievements(Iterable<Achievement> claimed) {
    _claimedAchievements
      ..clear()
      ..addAll(claimed);
  }

  int achievementProgress(Achievement achievement) {
    if (achievementClaimed(achievement)) return achievement.target;
    final progress = switch (achievement) {
      Achievement.firstRun ||
      Achievement.runs25 ||
      Achievement.runs100 => infiniteRuns,
      Achievement.distance500 ||
      Achievement.distance1000 ||
      Achievement.distance2500 ||
      Achievement.distance5000 => infiniteBest,
      Achievement.score10000 ||
      Achievement.score25000 ||
      Achievement.score100000 ||
      Achievement.score500000 ||
      Achievement.score1000000 => infiniteBestScore,
      Achievement.boss1 ||
      Achievement.boss3 ||
      Achievement.boss6 => infiniteBestBosses,
      Achievement.stars12 ||
      Achievement.stars30 ||
      Achievement.stars60 ||
      Achievement.stars120 ||
      Achievement.stars200 => totalStars,
      Achievement.merge128 ||
      Achievement.merge256 ||
      Achievement.merge512 ||
      Achievement.merge1024 ||
      Achievement.merge2048 ||
      Achievement.merge4096 => mergeHighest,
      Achievement.mergeRuns25 || Achievement.mergeRuns100 => mergeRuns,
      Achievement.visits3 ||
      Achievement.visits7 ||
      Achievement.visits14 ||
      Achievement.visits30 ||
      Achievement.visits60 => dailyPrizes.claimed,
    };
    return progress.clamp(0, achievement.target);
  }

  bool achievementEarned(Achievement achievement) =>
      achievementProgress(achievement) >= achievement.target;

  int get achievementsReady => Achievement.values
      .where((a) => achievementEarned(a) && !achievementClaimed(a))
      .length;

  Future<bool> claimAchievement(Achievement achievement) async {
    if (achievementClaimed(achievement) || !achievementEarned(achievement)) {
      return false;
    }
    // Mark and credit together before awaiting, so repeated taps cannot pay twice.
    _claimedAchievements.add(achievement);
    wallet += achievement.coins;
    onAnalyticsEvent?.call('unlock_achievement', {
      'achievement_id': achievement.name,
    });
    _earned(achievement.coins, 'achievement');
    await saveEconomy();
    return true;
  }

  BallCosmetic? get prizeBall {
    final choices =
        BallCosmetic.values
            .where(
              (b) => !b.purchaseOnly && !b.seasonal && !ownedBalls.contains(b),
            )
            .toList()
          ..sort((a, b) => a.cost.compareTo(b.cost));
    return choices.firstOrNull;
  }

  PlatformStyle? get prizePlatform {
    final choices =
        PlatformStyle.values
            .where(
              (p) =>
                  !p.purchaseOnly && !p.seasonal && !ownedPlatforms.contains(p),
            )
            .toList()
          ..sort((a, b) => a.cost.compareTo(b.cost));
    return choices.firstOrNull;
  }

  Future<String?> claimDailyPrize({
    DateTime? now,
    bool platform = false,
  }) async {
    if (_claimingDailyPrize) return null;
    _claimingDailyPrize = true;
    try {
      // Explicit dates are used by deterministic tests only, never release builds.
      final date = (!kReleaseMode ? now : null) ?? await refreshRewardTime();
      if (date == null || !dailyPrizes.canClaim(date)) return null;
      dailyPrizes.recordVisit(date);
      final day = dailyPrizes.nextDay;
      final String reward;
      var coinsPaid = 0;
      var rewardType = 'coins';
      if (!DailyPrizes.isGearDay(day)) {
        coinsPaid = DailyPrizes.coinReward(day);
        wallet += coinsPaid;
        reward = '$coinsPaid coins';
      } else {
        final ball = prizeBall;
        final rail = prizePlatform;
        if (rail != null && (platform || ball == null)) {
          ownedPlatforms.add(rail);
          reward = '${rail.label} platform';
          rewardType = 'platform';
        } else if (ball != null) {
          ownedBalls.add(ball);
          reward = '${ball.label} ball';
          rewardType = 'ball';
        } else {
          coinsPaid = 100;
          wallet += coinsPaid;
          reward = '100 coins';
        }
      }
      onAnalyticsEvent?.call('daily_prize_claimed', {
        'day': day,
        'reward_type': rewardType,
      });
      _earned(coinsPaid, 'daily_prize');
      // Update before awaiting storage so rapid taps cannot claim twice.
      dailyPrizes.streak = day;
      dailyPrizes.claimed++;
      dailyPrizes.lastClaim = DailyChallenge.day(date);
      await saveEconomy();
      return reward;
    } finally {
      _claimingDailyPrize = false;
    }
  }

  BallCosmetic selectedBall = BallCosmetic.steel;
  // Retain the legacy backup fields at full response for older app versions.
  double get analogSensitivity => 1.0;
  double get twoFingerSensitivity => 1.0;
  PlatformStyle selectedPlatform = PlatformStyle.classic;
  final ownedPlatforms = <PlatformStyle>{PlatformStyle.classic};
  double get equipmentMultiplier =>
      1 + selectedBall.scoreBonus + selectedPlatform.scoreBonus;
  final ownedBalls = <BallCosmetic>{BallCosmetic.steel};
  final _bankedCoins = Expando<({int serial, int count})>();
  final _doubledCoinRuns = Expando<int>();
  Future<void> _economyWrites = Future<void>.value();

  bool infiniteCoinsDoubled(BalanceGame game) =>
      _doubledCoinRuns[game] == game.runSerial;

  bool canDoubleInfiniteCoins(BalanceGame game) =>
      game.started &&
      game.infinite &&
      game.finished &&
      game.lives <= 0 &&
      !game.won &&
      !game.practice &&
      game.coinsCollected > 10 &&
      !infiniteCoinsDoubled(game);

  /// Called only after the ad reward is earned and the ad has closed.
  /// The collected-coin ledger stays unchanged, so banking cannot pay again.
  bool canDoubleLevelCoins(BalanceGame game) =>
      earnedLevelCoinPrize(game) &&
      game.mode == GameMode.classic &&
      game.won &&
      game.finished &&
      !infiniteCoinsDoubled(game);

  bool canDoubleMergeCoins(BalanceGame game) =>
      game.started &&
      game.merging &&
      game.finished &&
      game.lives <= 0 &&
      !game.won &&
      !game.practice &&
      game.coinsCollected > 10 &&
      !infiniteCoinsDoubled(game);

  bool doubleRunCoins(BalanceGame game) {
    if (canDoubleMergeCoins(game)) {
      bankCoins(game);
      return _creditCoinDouble(game);
    }
    if (!canDoubleLevelCoins(game)) return doubleInfiniteCoins(game);
    return _creditCoinDouble(game);
  }

  bool doubleInfiniteCoins(BalanceGame game) {
    if (!canDoubleInfiniteCoins(game)) return false;
    bankCoins(game);
    return _creditCoinDouble(game);
  }

  bool _creditCoinDouble(BalanceGame game) {
    _doubledCoinRuns[game] = game.runSerial;
    wallet += game.coinsCollected;
    _earned(game.coinsCollected, 'ad_double');
    unawaited(saveEconomy());
    return true;
  }

  bool bankCoins(BalanceGame game) {
    if ((!game.infinite && !game.merging) || game.practice) return false;
    final previous = _bankedCoins[game];
    final count = previous?.serial == game.runSerial ? previous!.count : 0;
    final delta = game.coinsCollected - count;
    if (delta <= 0) return false;
    _bankedCoins[game] = (serial: game.runSerial, count: game.coinsCollected);
    wallet += delta;
    _earned(delta, 'run_${game.mode.name}');
    unawaited(saveEconomy());
    return true;
  }

  bool selectBall(BallCosmetic ball) {
    if (ball.seasonal && !ownedBalls.contains(ball)) return false;
    if (!ownedBalls.contains(ball)) {
      if (!canAfford(ball.cost)) return false;
      if (!unlimitedCoins) wallet -= ball.cost;
      _spent(ball.cost, 'ball_${ball.name}');
      ownedBalls.add(ball);
    }
    selectedBall = ball;
    unawaited(saveEconomy());
    return true;
  }

  bool selectPlatform(PlatformStyle platform) {
    if (platform.seasonal && !ownedPlatforms.contains(platform)) return false;
    if (!ownedPlatforms.contains(platform)) {
      if (!canAfford(platform.cost)) return false;
      if (!unlimitedCoins) wallet -= platform.cost;
      _spent(platform.cost, 'platform_${platform.name}');
      ownedPlatforms.add(platform);
    }
    selectedPlatform = platform;
    unawaited(saveEconomy());
    return true;
  }

  Future<void> saveEconomy() {
    if (_loadFailed) return _economyWrites;
    // Snapshot and serialize wallet transactions; an older save cannot undo a purchase.
    final data = jsonEncode({
      'wallet': wallet,
      'paidLevelStars': paidLevelStars,
      'survivalUpgrades': survivalUpgrades.map(
        (upgrade, level) => MapEntry(upgrade.name, level),
      ),
      'dailyPrizes': dailyPrizes.toJson(),
      'claimedAchievements': _claimedAchievements.map((a) => a.name).toList(),
      'owned': ownedBalls.map((b) => b.name).toList(),
      'selected': selectedBall.name,
      'bestScore': infiniteBestScore > _pendingBestScore
          ? infiniteBestScore
          : _pendingBestScore,
      'bestBosses': infiniteBestBosses,
      'platforms': ownedPlatforms.map((p) => p.name).toList(),
      'platform': selectedPlatform.name,
    });
    _economyWrites = _economyWrites.then((_) async {
      try {
        await storage.setString(_economyKey, data);
        onProgressSaved?.call();
      } catch (_) {
        available = false;
      }
    });
    return _economyWrites;
  }

  void _loadEconomy(String? raw) {
    if (raw == null) return;
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return;
      restorePaidLevelStars(data['paidLevelStars']);
      final upgrades = data['survivalUpgrades'];
      if (upgrades is Map) {
        for (final upgrade in SurvivalUpgrade.values) {
          final level = upgrades[upgrade.name];
          if (level is int)
            survivalUpgrades[upgrade] = level.clamp(0, upgrade.maxLevel);
        }
      }
      dailyPrizes = DailyPrizes.fromJson(data['dailyPrizes']);
      final claimed = data['claimedAchievements'];
      if (claimed is List) {
        _claimedAchievements.addAll(
          Achievement.values.where((a) => claimed.contains(a.name)),
        );
      }
      if (data['wallet'] is int)
        wallet = (data['wallet'] as int).clamp(0, 1 << 30);
      if (data['bestScore'] is int)
        infiniteBestScore = (data['bestScore'] as int).clamp(0, 1 << 30);
      if (data['bestBosses'] is int)
        infiniteBestBosses = (data['bestBosses'] as int).clamp(0, 99);
      final platforms = data['platforms'];
      if (platforms is List)
        ownedPlatforms.addAll(
          PlatformStyle.values.where((p) => platforms.contains(p.name)),
        );
      selectedPlatform =
          ownedPlatforms.where((p) => p.name == data['platform']).firstOrNull ??
          PlatformStyle.classic;
      final owned = data['owned'];
      if (owned is List)
        ownedBalls.addAll(
          BallCosmetic.values.where((b) => owned.contains(b.name)),
        );
      selectedBall =
          ownedBalls.where((b) => b.name == data['selected']).firstOrNull ??
          BallCosmetic.steel;
    } catch (_) {
      /* Invalid economy data does not prevent launching the game. */
    }
  }

  int mergeBest = 0, mergeHighest = 2, mergeRuns = 0;
  bool sound = true, music = true, haptics = true;
  double soundVolume = 1, musicVolume = 1;
  double get effectiveSoundVolume => sound ? soundVolume : 0;
  double get effectiveMusicVolume => music ? musicVolume : 0;

  void setAudioLevel({required bool forMusic, required double value}) {
    final level = value.clamp(0.0, 1.0);
    if (forMusic) {
      music = level > 0;
      if (level > 0) musicVolume = level;
    } else {
      sound = level > 0;
      if (level > 0) soundVolume = level;
    }
  }

  void toggleAudioMute({required bool forMusic}) {
    if (forMusic) {
      music = !music;
      if (music && musicVolume <= 0) musicVolume = 1;
    } else {
      sound = !sound;
      if (sound && soundVolume <= 0) soundVolume = 1;
    }
  }

  bool available = true;

  /// A failed read leaves defaults in memory; writing them would erase the
  /// player's real save, so this session keeps its progress in memory only.
  bool _loadFailed = false;

  void resumeSavingAfterRestore() => _loadFailed = false;
  bool tutorialSeen = false;
  TutorialProgress tutorial = TutorialProgress();
  Future<void> _tutorialWrites = Future<void>.value();
  ControlMode _controlMode = ControlMode.twoFinger;
  bool haloJoystick = false;

  /// The mode the menu's Continue card offers: the one last played.
  GameMode lastPlayedMode = GameMode.infinite;

  bool _oneFingerPadAvailable = true;
  bool get oneFingerPadAvailable => _oneFingerPadAvailable;
  bool _needsInitialControlDefault = false;
  ControlMode get preferredControlMode => _controlMode;
  ControlMode get controlMode =>
      !_oneFingerPadAvailable &&
          _controlMode == ControlMode.oneFinger &&
          !haloJoystick
      ? ControlMode.twoFinger
      : _controlMode;
  set controlMode(ControlMode value) {
    _controlMode = value;
    _needsInitialControlDefault = false;
  }

  /// Layout fallback is temporary; save/export the player's actual choice.
  void applyControlLayout({required double shortestSide}) {
    if (!shortestSide.isFinite || shortestSide <= 0) return;
    _oneFingerPadAvailable = allowsOneFingerPad(shortestSide);
  }

  /// Persist the default once the app has a usable window.
  bool applyInitialControlDefault({required double shortestSide}) {
    if (!_needsInitialControlDefault ||
        !shortestSide.isFinite ||
        shortestSide <= 0) {
      return false;
    }
    controlMode = ControlMode.twoFinger;
    return true;
  }

  int classicLevel = 1;
  CabinetStyle cabinet = CabinetStyle.brass;
  final levelRecords = <String, LevelRecord>{};
  final dailyRecords = <String, LevelRecord>{};
  final _recordedRuns = Expando<int>();
  String recordKey(int level, ControlMode control) => '${control.name}:$level';
  bool hasCollectedLevelStar(int level) => ControlMode.values.any(
    (mode) => ((levelRecords[recordKey(level, mode)]?.starMask ?? 0) & 8) != 0,
  );
  LevelRecord levelRecord(int level, [ControlMode? control]) {
    final record =
        levelRecords[recordKey(level, control ?? controlMode)] ??
        const LevelRecord();
    return hasCollectedLevelStar(level) ? record.withCollectedStar() : record;
  }

  /// A pickup becomes permanent only after winning the current run.
  bool bankLevelStar(BalanceGame game) {
    if (game.mode != GameMode.classic ||
        !game.finished ||
        !game.won ||
        !game.levelStarCollected ||
        hasCollectedLevelStar(game.level))
      return false;
    final key = recordKey(game.level, game.controlMode);
    levelRecords[key] = (levelRecords[key] ?? const LevelRecord())
        .withCollectedStar();
    unawaited(save());
    return true;
  }

  /// Remove pickups saved by the old rules on levels never completed.
  void clearUnwonLevelStars() {
    for (var level = 1; level <= ClassicLevels.count; level++) {
      final completed = ControlMode.values.any(
        (mode) =>
            ((levelRecords[recordKey(level, mode)]?.starMask ?? 0) & 1) != 0,
      );
      if (completed) continue;
      for (final mode in ControlMode.values) {
        final key = recordKey(level, mode);
        final record = levelRecords[key];
        if (record == null || (record.starMask & 8) == 0) continue;
        levelRecords[key] = LevelRecord(
          starMask: record.starMask & 7,
          bestScore: record.bestScore,
          bestTime: record.bestTime,
          attempts: record.attempts,
        );
      }
    }
  }

  LevelRecord dailyRecord(String date, [ControlMode? control]) =>
      dailyRecords['${(control ?? controlMode).name}:$date'] ??
      const LevelRecord();
  int get totalStars {
    var total = 0;
    for (var level = 1; level <= ClassicLevels.count; level++) {
      total += LevelRecord.starCount(
        ControlMode.values.fold(
          0,
          (mask, mode) => mask | levelRecord(level, mode).starMask,
        ),
      );
    }
    return total;
  }

  bool isClassicLevelUnlocked(int level) =>
      level >= 1 &&
      level <= ClassicLevels.count &&
      (temporaryLevelAccess || ClassicLevels.isUnlocked(level, totalStars));

  bool selectClassicLevel(int level) {
    if (!isClassicLevelUnlocked(level)) return false;
    classicLevel = level;
    return true;
  }

  bool isUnlocked(CabinetStyle style) => totalStars >= style.requiredStars;
  bool selectCabinet(CabinetStyle style) {
    if (!isUnlocked(style)) return false;
    cabinet = style;
    return true;
  }

  Future<void> completeTutorial() async {
    tutorialSeen = true;
    tutorial.step = TutorialStep.completed;
    await saveTutorial();
    if (_loadFailed) return;
    try {
      await storage.setBool('gilt.tutorial.v1.seen', true);
    } catch (_) {
      available = false;
    }
  }

  Future<void> saveTutorial() {
    if (_loadFailed) return _tutorialWrites;
    final snapshot = jsonEncode(tutorial.toJson());
    _tutorialWrites = _tutorialWrites.then((_) async {
      try {
        await storage.setString('gilt.tutorial.v2', snapshot);
        onProgressSaved?.call();
      } catch (_) {
        available = false;
      }
    });
    return _tutorialWrites;
  }

  Future<void> replayTutorial() {
    tutorialSeen = false;
    tutorial = TutorialProgress(twoFingerReplay: true);
    return saveTutorial();
  }

  /// A finished Infinite run still waiting on the revive offer. Saves count
  /// it, so a process kill in the background cannot lose a new best; the
  /// final [recordResult] supersedes it.
  int _pendingRuns = 0, _pendingBestScore = 0, _pendingBest = 0;

  int _pendingMergeRuns = 0, _pendingMergeBest = 0, _pendingMergeHighest = 2;

  Future<void> saveProvisionalMerge(BalanceGame game) {
    if (game.merging &&
        game.finished &&
        _recordedRuns[game] != game.runSerial) {
      bankCoins(game);
      _pendingMergeRuns = 1;
      if (game.score > _pendingMergeBest) _pendingMergeBest = game.score;
      if (game.mergeRun.highest > _pendingMergeHighest) {
        _pendingMergeHighest = game.mergeRun.highest;
      }
    }
    return save();
  }

  Future<void> saveProvisionalInfinite(BalanceGame game) {
    if (game.infinite &&
        game.finished &&
        !game.practice &&
        _recordedRuns[game] != game.runSerial) {
      bankCoins(game);
      _pendingRuns = 1;
      if (game.score > _pendingBestScore) _pendingBestScore = game.score;
      if (game.metres > _pendingBest) _pendingBest = game.metres;
    }
    return save();
  }

  static const shopAdCoins = 300;
  Future<void> creditShopAd() {
    wallet += shopAdCoins;
    _earned(shopAdCoins, 'shop_ad');
    return saveEconomy();
  }

  // Store the paid tier with the wallet so a retry cannot repeat a payment.
  final _paidStars = <int, int>{};
  Map<String, int> get paidLevelStars =>
      _paidStars.map((k, v) => MapEntry('$k', v));
  void restorePaidLevelStars(Object? data) {
    _paidStars.clear();
    if (data is Map) {
      for (var level = 1; level <= ClassicLevels.count; level++) {
        final count = data['$level'];
        if (count is int && count > 0 && count <= 4) _paidStars[level] = count;
      }
    } else {
      for (var level = 1; level <= ClassicLevels.count; level++) {
        if (hasCompletedLevel(level)) _paidStars[level] = 4;
      }
    }
  }

  int remainingLevelPrize(int level) =>
      classicLevelCoinPrize(level) * (4 - (_paidStars[level] ?? 0)) ~/ 4;

  final _levelPrizeRuns = Expando<int>();

  bool earnedLevelCoinPrize(BalanceGame game) =>
      _levelPrizeRuns[game] == game.runSerial;

  bool hasCompletedLevel(int level) => ControlMode.values.any(
    (mode) => (levelRecord(level, mode).starMask & 1) != 0,
  );

  bool recordResult(BalanceGame game) {
    if (game.winterChallenge) {
      if (!game.finished || _recordedRuns[game] == game.runSerial) return false;
      _recordedRuns[game] = game.runSerial;
      if (game.won &&
          game.completed == 10 &&
          game.winterStartedAt != null &&
          WinterEvent.activeAt(game.winterStartedAt!)) {
        if (ownedPlatforms.add(PlatformStyle.candyCane)) {
          onAnalyticsEvent?.call('winter_challenge_completed', {
            'event_id': WinterEvent.id,
          });
          unawaited(saveEconomy());
        }
      }
      return false;
    }
    bankLevelStar(game);
    bankCoins(game);
    if (game.merging && game.finished) {
      _pendingMergeRuns = 0;
      final improved = game.score > mergeBest;
      if (improved) mergeBest = game.score;
      if (game.mergeRun.highest > mergeHighest)
        mergeHighest = game.mergeRun.highest;
      if (_recordedRuns[game] != game.runSerial) {
        mergeRuns++;
      }
      _recordedRuns[game] = game.runSerial;
      return improved;
    }
    if (!game.finished ||
        game.practice ||
        _recordedRuns[game] == game.runSerial)
      return false;
    _recordedRuns[game] = game.runSerial;
    final stars = LevelRecord.starCount(
      game.earnedStarMask |
          (game.mode == GameMode.classic && hasCollectedLevelStar(game.level)
              ? 8
              : 0),
    );
    final paid = _paidStars[game.level] ?? 0;
    if (game.mode == GameMode.classic && game.won && stars > paid) {
      _levelPrizeRuns[game] = game.runSerial;
      _paidStars[game.level] = stars;
      final prize = classicLevelCoinPrize(game.level) * (stars - paid) ~/ 4;
      game.coinsCollected += prize;
      wallet += prize;
      unawaited(saveEconomy());
    }
    if (game.infinite) {
      _pendingRuns = 0;
      infiniteRuns++;
      final improved = game.score > infiniteBestScore;
      recordInfinitePace(game.score);
      if (improved) infiniteBestScore = game.score;
      if (game.metres > infiniteBest) infiniteBest = game.metres;
      if (game.bossesCleared > infiniteBestBosses) {
        infiniteBestBosses = game.bossesCleared;
        unawaited(saveEconomy());
      }
      return improved;
    }
    final records = game.daily ? dailyRecords : levelRecords;
    final key = game.daily
        ? '${game.controlMode.name}:${game.dailyKey}'
        : recordKey(game.level, game.controlMode);
    final previous = records[key] ?? const LevelRecord();
    records[key] = previous.withRun(
      pickupStars: game.dailyStarsCollected,
      mask: game.earnedStarMask,
      score: game.mode == GameMode.classic ? 0 : game.score,
      seconds: game.elapsed,
      won: game.won,
    );
    if (game.daily) {
      final dates =
          dailyRecords.keys.map((k) => k.split(':').last).toSet().toList()
            ..sort();
      final expired = dates
          .take((dates.length - 32).clamp(0, dates.length))
          .toSet();
      dailyRecords.removeWhere((k, _) => expired.contains(k.split(':').last));
    } else {
      runs++;
      if (game.mode != GameMode.classic && game.score > best) best = game.score;
    }
    // A win moves the menu on to the next level, whichever button leaves the
    // result screen. Replaying an older level does not pull progress back.
    if (game.mode == GameMode.classic &&
        game.won &&
        classicLevel == game.level) {
      selectClassicLevel(game.level + 1);
    }
    return game.mode != GameMode.classic && game.score > previous.bestScore;
  }

  void _loadRecords(String? raw) {
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      for (final pair in [('levels', levelRecords), ('daily', dailyRecords)]) {
        final source = data[pair.$1];
        if (source is! Map<String, dynamic>) continue;
        for (final entry in source.entries) {
          final validKey = pair.$1 == 'levels'
              ? RegExp(
                      r'^(oneFinger|twoFinger|analog|tiltLift|boardTilt):[1-9]\d*$',
                    ).hasMatch(entry.key) &&
                    int.parse(entry.key.split(':').last) <= ClassicLevels.count
              : RegExp(
                  r'^(oneFinger|twoFinger|analog|tiltLift|boardTilt):\d{4}-\d{2}-\d{2}$',
                ).hasMatch(entry.key);
          if (validKey && entry.value is Map<String, dynamic>) {
            pair.$2[entry.key] = LevelRecord.fromJson(entry.value);
          }
        }
      }
      clearUnwonLevelStars();
      final saved = CabinetStyle.values
          .where((c) => c.name == data['cabinet'])
          .firstOrNull;
      if (saved != null && isUnlocked(saved)) cabinet = saved;
    } catch (_) {
      /* A damaged progression record must not prevent launch. */
    }
  }

  // Recognize returning players without loading retired route records.
  static bool _hasLegacyMazeProgress(String? raw) {
    if (raw == null) return false;
    try {
      final data = jsonDecode(raw);
      return data is Map &&
          ((data['runs'] is num && data['runs'] > 0) ||
              (data['times'] is Map && (data['times'] as Map).isNotEmpty));
    } catch (_) {
      return false;
    }
  }

  Future<void> load() async {
    try {
      tutorialSeen = await storage.getBool('gilt.tutorial.v1.seen') ?? false;
      final savedOneFinger = await storage.getBool('gilt.oneFinger');
      haloJoystick = await storage.getBool('gilt.haloJoystick') ?? false;
      controlMode = (savedOneFinger ?? haloJoystick)
          ? ControlMode.oneFinger
          : ControlMode.twoFinger;
      final savedMode = await storage.getString('gilt.controlMode');
      controlMode =
          (ControlMode.values.where((m) => m.name == savedMode).firstOrNull ??
                  _controlMode)
              .supportedMode;
      _needsInitialControlDefault =
          savedMode == null && savedOneFinger == null && !haloJoystick;
      final savedLastMode = await storage.getString('gilt.lastPlayedMode');
      lastPlayedMode =
          GameMode.values.where((m) => m.name == savedLastMode).firstOrNull ??
          GameMode.infinite;
      classicLevel = (await storage.getInt('gilt.classicLevel') ?? 1).clamp(
        1,
        ClassicLevels.count,
      );
      best = await storage.getInt('gilt.best') ?? 0;
      runs = await storage.getInt('gilt.runs') ?? 0;
      mergeBest = await storage.getInt('gilt.merge.best') ?? 0;
      mergeHighest = await storage.getInt('gilt.merge.highest') ?? 2;
      mergeRuns = await storage.getInt('gilt.merge.runs') ?? 0;
      infiniteBest = await storage.getInt('gilt.ascent.best') ?? 0;
      infiniteRuns = await storage.getInt('gilt.ascent.runs') ?? 0;
      sound = await storage.getBool('gilt.sound') ?? true;
      // Preserve an existing player's mute preference when migrating.
      music = await storage.getBool('gilt.music') ?? sound;
      final savedSound = await storage.getDouble('gilt.soundVolume') ?? 1;
      final savedMusic = await storage.getDouble('gilt.musicVolume') ?? 1;
      soundVolume = savedSound.isFinite ? savedSound.clamp(0.0, 1.0) : 1;
      musicVolume = savedMusic.isFinite ? savedMusic.clamp(0.0, 1.0) : 1;
      haptics = await storage.getBool('gilt.haptics') ?? true;
      _loadRecords(await storage.getString('gilt.mastery.v1'));
      final legacyMaze = await storage.getString('gilt.maze.v1');
      _loadEconomy(await storage.getString(_economyKey));
      final pacing = await storage.getString('gilt.ascent.pacing.v1');
      try {
        restoreInfinitePacing(pacing == null ? null : jsonDecode(pacing));
      } catch (_) {
        /* A damaged pacing save only resets the hidden opening pace. */
      }
      if (pacing == null) _legacyBestScore = infiniteBestScore;
      final savedTutorial = await storage.getString('gilt.tutorial.v2');
      if (savedTutorial != null) {
        try {
          final data = jsonDecode(savedTutorial);
          if (data is Map<String, dynamic>)
            tutorial = TutorialProgress.fromJson(data);
        } catch (_) {
          /* A damaged tutorial save must not discard the profile. */
        }
        tutorialSeen = !tutorial.active;
      } else if (tutorialSeen ||
          runs + infiniteRuns + mergeRuns > 0 ||
          levelRecords.isNotEmpty ||
          dailyRecords.isNotEmpty ||
          _hasLegacyMazeProgress(legacyMaze)) {
        tutorial = TutorialProgress(step: TutorialStep.completed);
        tutorialSeen = true;
      }
    } catch (_) {
      available = false;
      _loadFailed = true;
    }
  }

  Future<void> save() async {
    if (_loadFailed) return;
    await saveEconomy();
    try {
      await storage.setInt(
        'gilt.merge.best',
        mergeBest > _pendingMergeBest ? mergeBest : _pendingMergeBest,
      );
      await storage.setInt(
        'gilt.merge.highest',
        mergeHighest > _pendingMergeHighest
            ? mergeHighest
            : _pendingMergeHighest,
      );
      await storage.setInt('gilt.merge.runs', mergeRuns + _pendingMergeRuns);
      await storage.setInt('gilt.best', best);
      await storage.setInt('gilt.runs', runs);
      await storage.setInt(
        'gilt.ascent.best',
        infiniteBest > _pendingBest ? infiniteBest : _pendingBest,
      );
      await storage.setInt('gilt.ascent.runs', infiniteRuns + _pendingRuns);
      await storage.setString(
        'gilt.ascent.pacing.v1',
        jsonEncode(infinitePacing),
      );
      await storage.setBool('gilt.sound', sound);
      await storage.setBool('gilt.music', music);
      await storage.setDouble('gilt.soundVolume', soundVolume);
      await storage.setDouble('gilt.musicVolume', musicVolume);
      await storage.setBool('gilt.haptics', haptics);
      await storage.setBool(
        'gilt.oneFinger',
        _controlMode == ControlMode.oneFinger,
      );
      await storage.setString('gilt.controlMode', _controlMode.name);
      await storage.setBool('gilt.haloJoystick', haloJoystick);
      await storage.setString('gilt.lastPlayedMode', lastPlayedMode.name);
      await storage.setDouble('gilt.analogSensitivity', analogSensitivity);
      await storage.setDouble(
        'gilt.twoFingerSensitivity',
        twoFingerSensitivity,
      );
      await storage.setInt('gilt.classicLevel', classicLevel);
      await storage.setString(
        'gilt.mastery.v1',
        jsonEncode({
          'levels': levelRecords.map((k, v) => MapEntry(k, v.toJson())),
          'daily': dailyRecords.map((k, v) => MapEntry(k, v.toJson())),
          'cabinet': cabinet.name,
        }),
      );
      onProgressSaved?.call();
    } catch (_) {
      available = false;
    }
  }
}

class GameFeedback {
  GameFeedback({
    MusicOutput Function()? musicOutput,
    Future<void> Function(String asset, double volume)? effectOutput,
    Duration Function()? soundClock,
  }) : _musicFactory = musicOutput ?? AdaptiveAudioMusicOutput.new,
       _effectOutput = effectOutput {
    final watch = Stopwatch()..start();
    _soundClock = soundClock ?? () => watch.elapsed;
  }
  final MusicOutput Function() _musicFactory;
  final Future<void> Function(String asset, double volume)? _effectOutput;
  late final Duration Function() _soundClock;
  Duration? _lastPickupSound;
  // One low-latency player per effect, so a coin cannot cut off a target.
  final _players = <String, AudioPlayer>{};
  final _effectLevels = <String, double>{};
  double _soundGain = 1;
  Future<void> setSoundVolume(double value) async {
    if (_soundGain == value) return;
    _soundGain = value;
    _enemyAudio.volume = value;
    if (value == 0) _enemyAudio.setEnabled(false);
    for (final entry in _players.entries.toList()) {
      if (_soundGain != value) return;
      try {
        if (value == 0) {
          await entry.value.stop();
        } else {
          await entry.value.setVolume(
            (_effectLevels[entry.key] ?? .55) * value,
          );
        }
      } catch (_) {
        /* Audio may be unavailable. */
      }
    }
  }

  final _enemyAudio = EnemyAudio();
  void setEnemyEffectsEnabled(bool enabled) => _enemyAudio.setEnabled(enabled);
  Future<void> playEnemy(EnemyCue cue) => _enemyAudio.play(cue);
  static bool _sharedContext = false;

  /// Effects and music are two players in one app. Left at the plugin's
  /// default, every effect requests full audio focus, and Android answers by
  /// revoking it from the music, which then stops for good. Mixing instead of
  /// grabbing focus lets the coin land over the loop.
  Future<void> _shareAudioFocus() async {
    if (_sharedContext) return;
    _sharedContext = true;
    try {
      await AudioPlayer.global.setAudioContext(gameAudioContext());
    } catch (_) {
      /* An unavailable audio platform must never interrupt a run. */
    }
  }

  /// [mode] lets a mode replace a shared cue: Infinite has its own lost-heart
  /// sound, and the classic levels their own target-hole sound and a win
  /// sound chosen by the [stars] the level earned.
  Future<void> play(
    GameEvent event,
    PlayerProfile profile, {
    GameMode? mode,
    int? stars,
  }) async {
    if (profile.haptics) {
      if (event == GameEvent.miss) {
        HapticFeedback.heavyImpact();
      } else {
        if (event == GameEvent.bumper) {
          HapticFeedback.lightImpact();
        } else {
          HapticFeedback.mediumImpact();
        }
      }
    }
    if (profile.effectiveSoundVolume <= 0) return;
    final pickup = event == GameEvent.coin;
    if (pickup) {
      final now = _soundClock();
      if (_lastPickupSound != null &&
          now - _lastPickupSound! < const Duration(milliseconds: 500))
        return;
      // Reserve before loading: magnet collections must not queue or overlap.
      _lastPickupSound = now;
    }
    final infiniteHeart = mode == GameMode.infinite && event == GameEvent.miss;
    final levelTarget = mode == GameMode.classic && event == GameEvent.target;
    final levelWin =
        mode == GameMode.classic &&
        event == GameEvent.complete &&
        stars != null;
    final bigWin = levelWin && stars >= 3;
    try {
      final baseVolume = switch (event) {
        GameEvent.coin => .025,
        GameEvent.merge => .16,
        GameEvent.bumper => .12,
        // The Infinite heart cue peaks about twice as loud as miss.wav.
        GameEvent.miss when infiniteHeart => .14,
        GameEvent.miss => .28,
        GameEvent.star => .22,
        GameEvent.life => .16,
        // The level cue peaks about twice as loud as target.wav.
        GameEvent.target when levelTarget => .12,
        GameEvent.target => .25,
        // Both win cues peak near full scale, louder than complete.wav.
        GameEvent.complete when bigWin => .36,
        GameEvent.complete when levelWin => .4,
        _ => .55,
      };
      final sound = event == GameEvent.bumper
          ? 'ui_select'
          : infiniteHeart
          ? 'infinite_heart_loss'
          : levelTarget
          ? 'level_target'
          : bigWin
          ? 'level_win_big'
          : levelWin
          ? 'level_win'
          : event.name;
      await _playEffect(sound, baseVolume, profile);
    } catch (_) {
      /* Audio restrictions must never interrupt a run. */
    }
  }

  /// One pop per result star as it appears.
  Future<void> playStarReveal(PlayerProfile profile) async {
    if (profile.effectiveSoundVolume <= 0) return;
    try {
      await _playEffect('star_reveal', .2, profile);
    } catch (_) {
      /* Audio restrictions must never interrupt a result screen. */
    }
  }

  Future<void> _playEffect(
    String sound,
    double baseVolume,
    PlayerProfile profile,
  ) async {
    final volume = baseVolume * profile.effectiveSoundVolume;
    if (_effectOutput != null) {
      await _effectOutput('audio/$sound.wav', volume);
      return;
    }
    await _shareAudioFocus();
    final key = '$sound:${sound == GameEvent.coin.name}';
    _effectLevels[key] = baseVolume;
    var player = _players[key];
    if (player == null) {
      player = _players[key] = createGameAudioPlayer();
      await player.setPlayerMode(PlayerMode.lowLatency);
    }
    await player.play(AssetSource('audio/$sound.wav'), volume: volume);
  }

  MusicOutput? _music;
  String? _track;
  int? _musicSession;
  bool _musicPlaying = false;
  bool _disposed = false;
  double _musicRate = 1, _musicVolume = .32;
  ({
    String? track,
    bool playing,
    double volume,
    double rate,
    int? session,
    MusicMix mix,
  })?
  _wantedMusic;
  ({
    String? track,
    bool playing,
    double volume,
    double rate,
    int? session,
    MusicMix mix,
  })?
  _handledMusic;
  Future<void>? _musicUpdate;

  /// Background music for the modes that want one. Passing a null track stops
  /// it; [playing] false holds it where it is, so pausing a run and resuming
  /// picks the loop up again rather than restarting it.
  Future<void> updateMusic({
    required String? track,
    required bool playing,
    double volume = .32,
    double playbackRate = 1,
    int? playbackSession,
    MusicMix mix = const MusicMix(1, 0, 0),
  }) async {
    if (_disposed ||
        (track == null && _track == null && _musicUpdate == null)) {
      return;
    }
    final request = (
      track: track,
      playing: playing,
      volume: volume.clamp(0.0, 1.0),
      rate: playbackRate.clamp(.5, 2.0),
      session: playbackSession,
      mix: mix,
    );
    _wantedMusic = request;
    // Coalesce ticker updates during asset loading. A later mute, pause or
    // rate replaces pending work instead of starting overlapping players.
    while (!_disposed && _handledMusic != _wantedMusic) {
      final pending = _musicUpdate;
      if (pending != null) {
        await pending;
        continue;
      }
      final completion = Completer<void>();
      _musicUpdate = completion.future;
      try {
        await _flushMusic();
      } finally {
        _musicUpdate = null;
        completion.complete();
      }
    }
  }

  Future<void> _flushMusic() async {
    while (!_disposed) {
      final request = _wantedMusic!;
      try {
        await _applyMusic(request);
      } catch (_) {
        /* Audio restrictions must never interrupt a run. */
      }
      _handledMusic = request;
      if (request == _wantedMusic) return;
    }
  }

  Future<void> _applyMusic(
    ({
      String? track,
      bool playing,
      double volume,
      double rate,
      int? session,
      MusicMix mix,
    })
    request,
  ) async {
    final track = request.track;
    if (track == null) {
      _track = null;
      _musicPlaying = false;
      _musicRate = 1;
      _musicSession = null;
      await _music?.stop();
      return;
    }
    if (_disposed) return;
    final newRecording = track != _track || request.session != _musicSession;
    // A prepared board must not briefly play audio before its starting touch.
    // Defer a new run's opening until play, while an existing pause holds it.
    if (newRecording && !request.playing) {
      if (_musicPlaying) {
        await _music?.pause();
        _musicPlaying = false;
      }
      return;
    }
    final music = _music ??= _musicFactory();
    if (music is AdaptiveMusicOutput) await music.setMix(request.mix);
    if (newRecording) {
      await music.play(track, request.volume);
      _track = track;
      _musicSession = request.session;
      _musicPlaying = true;
      _musicVolume = request.volume;
      _musicRate = double.nan;
    }
    if (_disposed || request != _wantedMusic) return;
    if (request.playing != _musicPlaying) {
      await (request.playing ? music.resume() : music.pause());
      _musicPlaying = request.playing;
    }
    // The platform expects playback to have started before changing rate.
    // Pause keeps position; resume re-applies a changed rate without seeking.
    if (request.playing && request.rate != _musicRate) {
      await music.setPlaybackRate(request.rate);
      _musicRate = request.rate;
    }
    if (request.volume != _musicVolume) {
      await music.setVolume(request.volume);
      _musicVolume = request.volume;
    }
  }

  void dispose() {
    _disposed = true;
    _enemyAudio.dispose();
    for (final player in _players.values) {
      player.dispose();
    }
    _players.clear();
    _music?.dispose();
  }
}
