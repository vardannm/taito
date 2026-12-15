import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/main.dart';
import 'package:balance_arcade/merge.dart';
import 'package:balance_arcade/merge_widgets.dart';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/rewarded_revive_ads.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'infinite_revive_test.dart' show FakeReviveAds;
import 'support/mode_navigation.dart';

void clearStream(BalanceGame game) {
  game.mergeRun.orbs.clear();
  game.mergeRun.gates.clear();
  game.mergeRun.coins.clear();
}

void fatalContact(BalanceGame game, {bool gate = false}) {
  clearStream(game);
  if (gate) {
    game.mergeRun.gates.add(MergeGate(game.mergeRun.head, y: game.ballY));
  } else {
    game.mergeRun.orbs.add(
      NumberOrb(game.ballX, game.ballY, game.mergeRun.head * 2),
    );
  }
}

Future<BalanceGame> launchMerge(
  WidgetTester tester,
  PlayerProfile profile,
  FakeReviveAds ads, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(ArcadeApp(profile: profile, reviveAds: ads));
  await tester.pump();
  await selectWorld(tester, 2);
  await startWorld(tester);
  await tester.pump(const Duration(milliseconds: 600));
  final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
  clearStream(game);
  return game;
}

Future<void> loseMerge(
  WidgetTester tester,
  BalanceGame game, {
  bool gate = false,
}) async {
  fatalContact(game, gate: gate);
  await tester.pump(const Duration(milliseconds: 40));
  expect(game.finished, isTrue);
  expect(game.lives, 0);
}

Future<void> tapOffer(WidgetTester tester, String key) async {
  final offer = find.byKey(ValueKey(key));
  await tester.ensureVisible(offer);
  await tester.tap(offer);
  await tester.pump();
}

void main() {
  late PlayerProfile profile;
  late FakeReviveAds ads;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    profile = PlayerProfile(unlimitedCoins: false)
      ..tutorialSeen = true
      ..sound = false
      ..music = false
      ..haptics = false
      ..controlMode = ControlMode.oneFinger
      ..wallet = 100;
    ads = FakeReviveAds();
  });

  for (final gate in [false, true]) {
    test(
      'continue after ${gate ? 'gate' : 'number'} preserves the run and avoids a second fatal contact',
      () {
        final game = BalanceGame()..start(gameMode: GameMode.merge2048);
        clearStream(game);
        game.mergeRun.collect(2);
        game.mergeRun.collect(2);
        game.mergeRun.coinsCollected = game.coinsCollected = 12;
        game.elapsed = 45;
        final serial = game.runSerial;
        final run = game.mergeRun;
        final segments = List.of(run.segments);
        final score = run.score;
        fatalContact(game, gate: gate);
        game.step(1 / 120);
        expect(game.canReviveMerge, isTrue);
        expect(game.reviveMerge(), isTrue);
        expect(game.mergeRun, same(run));
        expect(game.runSerial, serial);
        expect(run.segments, segments);
        expect(run.score, score);
        expect(game.coinsCollected, 12);
        expect(game.elapsed, greaterThanOrEqualTo(45));
        expect(run.ended, isFalse);
        expect(game.canControl, isTrue);
        expect(game.event, isNull);
        if (gate) {
          expect(run.gates.single.requiredValue, run.head);
          expect(run.gates.single.y, -24);
          expect(run.gatesPassed, 0);
        }
        game.step(1 / 120);
        expect(game.finished, isFalse);
        fatalContact(game);
        game.step(1 / 120);
        expect(game.reviveMerge(), isFalse);
        game.start(gameMode: GameMode.merge2048);
        fatalContact(game);
        game.step(1 / 120);
        expect(game.canReviveMerge, isTrue);
      },
    );
  }

  test('Merge revive requires a started, lost Merge run', () {
    for (final mode in GameMode.values) {
      final game = BalanceGame()..start(gameMode: mode);
      expect(game.reviveMerge(), isFalse);
      game.phase = GamePhase.over;
      expect(game.reviveMerge(), isFalse);
      game.lives = 0;
      game.won = true;
      expect(game.reviveMerge(), isFalse);
      game.won = false;
      expect(game.canReviveMerge, mode == GameMode.merge2048);
    }
  });

  test(
    'Merge doubles over 10 coins once, preserves banking and persists the bonus',
    () async {
      final game = BalanceGame()..start(gameMode: GameMode.merge2048);
      game.coinsCollected = 12;
      expect(profile.canDoubleMergeCoins(game), isFalse);
      fatalContact(game);
      game.mergeRun.coinsCollected = 12;
      game.step(1 / 120);
      for (final count in [0, 10, 11]) {
        game.coinsCollected = count;
        expect(profile.canDoubleMergeCoins(game), count > 10);
      }
      game.coinsCollected = 12;
      expect(profile.doubleRunCoins(game), isTrue);
      expect(profile.wallet, 124);
      expect(game.coinsCollected, 12);
      expect(profile.doubleRunCoins(game), isFalse);
      expect(profile.bankCoins(game), isFalse);
      await profile.saveEconomy();
      final restored = PlayerProfile(unlimitedCoins: false);
      await restored.load();
      expect(restored.wallet, 124);
      game.start(gameMode: GameMode.merge2048);
      game.phase = GamePhase.over;
      game.lives = 0;
      game.coinsCollected = 11;
      expect(profile.canDoubleMergeCoins(game), isTrue);
    },
  );

  test(
    'backgrounded continue offer saves records without counting a continued run twice',
    () async {
      final game = BalanceGame()..start(gameMode: GameMode.merge2048);
      game.mergeRun.collect(2);
      game.score = game.mergeRun.score;
      game.mergeRun.coinsCollected = 12;
      fatalContact(game);
      game.step(1 / 120);
      await profile.saveProvisionalMerge(game);
      await profile.saveProvisionalMerge(game);
      final pending = PlayerProfile(unlimitedCoins: false);
      await pending.load();
      expect(pending.mergeRuns, 1);
      expect(pending.mergeBest, 4);
      expect(pending.mergeHighest, 4);
      expect(pending.wallet, 112);
      expect(profile.mergeRuns, 0);
      expect(game.reviveMerge(), isTrue);
      game.mergeRun.collect(4);
      fatalContact(game);
      game.step(1 / 120);
      profile.recordResult(game);
      await profile.save();
      final finalProfile = PlayerProfile(unlimitedCoins: false);
      await finalProfile.load();
      expect(finalProfile.mergeRuns, 1);
      expect(finalProfile.mergeBest, 12);
      expect(finalProfile.mergeHighest, 8);
      expect(finalProfile.wallet, 112);
    },
  );

  for (final textScale in [1.0, 1.6]) {
    testWidgets(
      'rewarded continue keeps the snake and is available once at text scale $textScale',
      (tester) async {
        final game = await launchMerge(
          tester,
          profile,
          ads,
          textScale: textScale,
        );
        game.mergeRun.collect(2);
        final run = game.mergeRun;
        final serial = game.runSerial;
        await loseMerge(tester, game, gate: true);
        expect(find.byKey(const ValueKey('revive-offer')), findsOneWidget);
        expect(find.text('Watch ad · Continue'), findsOneWidget);
        expect(profile.mergeRuns, 0);
        await tapOffer(tester, 'watch-revive-ad');
        final dynamic state = tester.state(find.byType(GameScreen));
        state.watchReviveAd();
        state.declineRevive();
        expect(ads.calls, 1);
        expect(game.finished, isTrue);
        ads.pending!.complete(ReviveAdResult.earned);
        await tester.pump();
        expect(game.finished, isFalse);
        expect(game.mergeRun, same(run));
        expect(run.head, 4);
        expect(game.runSerial, serial);
        expect(profile.mergeRuns, 0);
        await loseMerge(tester, game);
        expect(find.byType(MergeResult), findsOneWidget);
        expect(find.byKey(const ValueKey('revive-offer')), findsNothing);
        expect(profile.mergeRuns, 1);
        await tester.pumpWidget(const SizedBox());
        expect(profile.mergeRuns, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final result in [ReviveAdResult.dismissed, ReviveAdResult.unavailable]) {
    testWidgets('$result grants no continue and permits retry or decline', (
      tester,
    ) async {
      final game = await launchMerge(tester, profile, ads);
      await loseMerge(tester, game);
      await tapOffer(tester, 'watch-revive-ad');
      ads.pending!.complete(result);
      await tester.pump();
      expect(game.finished, isTrue);
      expect(game.mergeReviveUsed, isFalse);
      expect(profile.mergeRuns, 0);
      expect(find.byKey(const ValueKey('revive-offer')), findsOneWidget);
      await tapOffer(tester, 'watch-revive-ad');
      expect(ads.calls, 2);
      ads.pending!.complete(result);
      await tester.pump();
      await tapOffer(tester, 'decline-revive');
      expect(find.byType(MergeResult), findsOneWidget);
      expect(profile.mergeRuns, 1);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'double offer appears over 10 coins and remains after declining continue',
    (tester) async {
      final game = await launchMerge(tester, profile, ads);
      game.mergeRun.coinsCollected = 10;
      await loseMerge(tester, game);
      expect(find.byKey(const ValueKey('coin-double-offer')), findsNothing);
      final dynamic state = tester.state(find.byType(GameScreen));
      state.start(GameMode.merge2048);
      await tester.pump();
      game.mergeRun.coinsCollected = 11;
      await loseMerge(tester, game);
      expect(find.byKey(const ValueKey('coin-double-offer')), findsOneWidget);
      await tapOffer(tester, 'decline-revive');
      expect(find.byType(MergeResult), findsOneWidget);
      expect(find.byKey(const ValueKey('coin-double-offer')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'coin ad ends the run, blocks navigation and credits only one earned bonus',
    (tester) async {
      final game = await launchMerge(tester, profile, ads);
      game.mergeRun.coinsCollected = 12;
      await loseMerge(tester, game);
      expect(profile.wallet, 112);
      await tapOffer(tester, 'watch-coin-double-ad');
      expect(find.byType(MergeResult), findsOneWidget);
      final dynamic state = tester.state(find.byType(GameScreen));
      state.watchCoinDoubleAd();
      state.watchReviveAd();
      state.start(GameMode.merge2048);
      expect(ads.calls, 1);
      expect(
        tester.widget<MergeResult>(find.byType(MergeResult)).onRetry,
        isNull,
      );
      expect(
        tester.widget<MergeResult>(find.byType(MergeResult)).onHome,
        isNull,
      );
      expect(profile.wallet, 112);
      ads.pending!.complete(ReviveAdResult.earned);
      await tester.pump();
      expect(profile.wallet, 124);
      expect(game.finished, isTrue);
      expect(find.byKey(const ValueKey('coins-doubled')), findsOneWidget);
      expect(find.text('+24 coins · Saved to wallet'), findsOneWidget);
      expect(find.byKey(const ValueKey('coin-double-offer')), findsNothing);
      state.watchCoinDoubleAd();
      expect(ads.calls, 1);
      expect(profile.mergeRuns, 1);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  for (final result in [ReviveAdResult.dismissed, ReviveAdResult.unavailable]) {
    testWidgets('$result pays no coin bonus and allows another attempt', (
      tester,
    ) async {
      final game = await launchMerge(tester, profile, ads);
      game.mergeRun.coinsCollected = 12;
      await loseMerge(tester, game);
      await tapOffer(tester, 'watch-coin-double-ad');
      ads.pending!.complete(result);
      await tester.pump();
      expect(profile.wallet, 112);
      expect(game.finished, isTrue);
      await tapOffer(tester, 'watch-coin-double-ad');
      expect(ads.calls, 2);
      ads.pending!.complete(ReviveAdResult.earned);
      await tester.pump();
      expect(profile.wallet, 124);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('continued runs can double the final coin total', (tester) async {
    final game = await launchMerge(tester, profile, ads);
    game.mergeRun.coinsCollected = 7;
    await loseMerge(tester, game);
    await tapOffer(tester, 'watch-revive-ad');
    ads.pending!.complete(ReviveAdResult.earned);
    await tester.pump();
    game.mergeRun.coinsCollected = 12;
    await loseMerge(tester, game);
    await tapOffer(tester, 'watch-coin-double-ad');
    ads.pending!.complete(ReviveAdResult.earned);
    await tester.pump();
    expect(profile.wallet, 124);
    expect(profile.mergeRuns, 1);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  for (final placement in ['watch-revive-ad', 'watch-coin-double-ad']) {
    testWidgets(
      'late $placement reward after disposal changes no game or wallet',
      (tester) async {
        final game = await launchMerge(tester, profile, ads);
        game.mergeRun.coinsCollected = 12;
        await loseMerge(tester, game);
        await tapOffer(tester, placement);
        await tester.pumpWidget(const SizedBox());
        ads.pending!.complete(ReviveAdResult.earned);
        await tester.pump();
        expect(profile.wallet, 112);
        expect(game.finished, isTrue);
        expect(profile.mergeRuns, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('unsupported ads show normal Merge results immediately', (
    tester,
  ) async {
    ads.supported = false;
    final game = await launchMerge(tester, profile, ads);
    game.mergeRun.coinsCollected = 12;
    await loseMerge(tester, game);
    expect(find.byType(MergeResult), findsOneWidget);
    expect(find.byKey(const ValueKey('revive-offer')), findsNothing);
    expect(find.byKey(const ValueKey('coin-double-offer')), findsNothing);
    expect(profile.wallet, 112);
    expect(profile.mergeRuns, 1);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
