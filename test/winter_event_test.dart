import 'dart:math' as math;
import 'package:balance_arcade/ball_cosmetics.dart';
import 'package:balance_arcade/ball_shop.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/main.dart';
import 'package:balance_arcade/platforms.dart';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/progress_backup.dart';
import 'package:balance_arcade/winter_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import '../tool/classic_level_routes.dart';

final during = DateTime.utc(2026, 12, 25, 12);

PlayerProfile winterProfile({DateTime Function()? clock}) =>
    PlayerProfile(
        eventClock: clock ?? () => during,
        rewardTime: () async => throw Exception('offline test clock'),
      )
      ..tutorialSeen = true
      ..sound = false
      ..music = false
      ..haptics = false;

Future<void> pumpMotion(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 650));
}

Future<void> openEvent(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('winter-event-button')));
  await pumpMotion(tester);
}

Future<void> completeEvent(WidgetTester tester, BalanceGame game) async {
  // Exercise the actual target contact and return transitions. Route planning
  // and a full input-driven run are separately verified below.
  while (!game.finished) {
    if (game.phase == GamePhase.playing) {
      final target = game.board.singleWhere((h) => h.target == game.target);
      game.ballX = target.x;
      game.left = game.right = target.y + BalanceGame.ballRadius;
      game.velocity = 0;
    }
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump();
}

class WinterDriver {
  int target = 0, index = 0;
  List<(double, double)> path = [];
  void move(BalanceGame game) {
    if (!game.canControl) return;
    if (game.target != target) {
      target = game.target;
      index = 0;
      final route = routeToTarget(
        WinterChallenge.level,
        WinterChallenge.level.holes.singleWhere((h) => h.target == target),
        gatesClosed: true,
      )!;
      path = [route.first];
      for (var i = 1; i < route.length - 1; i++) {
        final a = route[i - 1], b = route[i], c = route[i + 1];
        if ((b.$1 - a.$1) * (c.$2 - b.$2) != (b.$2 - a.$2) * (c.$1 - b.$1))
          path.add(b);
      }
      path.add(route.last);
    }
    var goal = path[index];
    if (index < path.length - 1 &&
        (game.ballX - goal.$1).abs() < 3 &&
        (game.ballY - goal.$2).abs() < 3 &&
        game.velocity.abs() < 7)
      goal = path[++index];
    final slope = ((goal.$1 - game.ballX) * .009 - game.velocity * .045).clamp(
      -.14,
      .14,
    );
    final height = goal.$2 + BalanceGame.ballRadius;
    final left = height - slope * (goal.$1 - 20),
        right = height + slope * (340 - goal.$1);
    for (var side = 0; side < 2; side++) {
      if (game.pivotTargets[side] == null) game.grabPivot(side);
      game.dragPivot(
        side,
        (side == 0 ? left : right) - game.pivotTargets[side]!,
      );
    }
  }
}

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  test(
    'event is inclusive at launch, ends after January 7 UTC and never recurs accidentally',
    () {
      expect(
        WinterEvent.activeAt(
          WinterEvent.startsAt.subtract(const Duration(microseconds: 1)),
        ),
        isFalse,
      );
      expect(WinterEvent.activeAt(WinterEvent.startsAt), isTrue);
      expect(
        WinterEvent.activeAt(
          WinterEvent.endsAt.subtract(const Duration(microseconds: 1)),
        ),
        isTrue,
      );
      expect(WinterEvent.activeAt(WinterEvent.endsAt), isFalse);
      expect(WinterEvent.activeAt(DateTime.utc(2027, 12, 25)), isFalse);
      expect(
        WinterEvent.activeAt(DateTime.parse('2027-01-08T03:59:59+04:00')),
        isTrue,
      );
      expect(
        WinterEvent.activeAt(DateTime.parse('2027-01-08T04:00:00+04:00')),
        isFalse,
      );
    },
  );

  test(
    'the gift is free, paid once, event-only, persistent and remains equippable afterward',
    () async {
      var now = during;
      final profile = winterProfile(clock: () => now)..wallet = 50;
      expect(profile.selectBall(BallCosmetic.snowGlobe), isFalse);
      expect(profile.selectPlatform(PlatformStyle.candyCane), isFalse);
      final claims = await Future.wait([
        profile.claimWinterGift(),
        profile.claimWinterGift(),
      ]);
      expect(claims, [true, false]);
      expect(profile.wallet, 50);
      expect(profile.selectedBall, BallCosmetic.steel);
      final reloaded = winterProfile(clock: () => now);
      await reloaded.load();
      expect(reloaded.ownedBalls, contains(BallCosmetic.snowGlobe));
      now = WinterEvent.endsAt;
      expect(reloaded.winterEventActive, isFalse);
      expect(reloaded.selectBall(BallCosmetic.snowGlobe), isTrue);
      expect(await winterProfile(clock: () => now).claimWinterGift(), isFalse);
      expect(reloaded.wallet, 50);
    },
  );

  test(
    'seasonal cosmetics do not enter the regular shop or daily prize pool',
    () {
      final profile = winterProfile()
        ..ownedBalls.addAll(ballShopOrder)
        ..ownedPlatforms.addAll(platformShopOrder);
      expect(profile.prizeBall, isNull);
      expect(profile.prizePlatform, isNull);
      expect(ballShopOrder, isNot(contains(BallCosmetic.snowGlobe)));
      expect(platformShopOrder, isNot(contains(PlatformStyle.candyCane)));
      expect(BallCosmetic.snowGlobe.scoreBonus, 0);
      expect(PlatformStyle.candyCane.scoreBonus, 0);
      expect(BallCosmetic.snowGlobe.magnetRadius, 0);
    },
  );

  test(
    'ten winter targets have safe routes even with all spring bars closed',
    () {
      final definition = WinterChallenge.level;
      expect(
        definition.holes.where((h) => h.target > 0).map((h) => h.target),
        orderedEquals(List.generate(10, (i) => i + 1)),
      );
      for (final target in definition.holes.where((h) => h.target > 0)) {
        expect(
          routeToTarget(definition, target, gatesClosed: true),
          isNotNull,
          reason: 'Target ${target.target}',
        );
        for (final other in definition.holes) {
          if (identical(target, other)) continue;
          expect(
            math.sqrt(
              math.pow(target.x - other.x, 2) + math.pow(target.y - other.y, 2),
            ),
            greaterThan(30),
          );
        }
      }
    },
  );

  test('Starry Ascent completes with real pivot input and all three hearts', () {
    final game = BalanceGame()
      ..setControlMode(ControlMode.twoFinger)
      ..start(winterChallenge: true, challengeDate: during);
    final driver = WinterDriver();
    for (var tick = 0; tick < 120000 && !game.finished; tick++) {
      if (tick % 4 == 0) driver.move(game);
      game.step(1 / 120);
    }
    expect(
      game.completed,
      10,
      reason:
          'target ${game.target}, phase ${game.phase}, ball ${game.ballX}/${game.ballY}',
    );
    expect(game.won, isTrue);
    expect(game.finished, isTrue);
    expect(game.lives, 3);
    expect(game.levelStar, isNull);
    expect(game.bumpers, hasLength(2));
    expect(game.gates, hasLength(2));
  });

  test(
    'completion awards the platform once, preserves campaign and daily data, and survives backup',
    () async {
      var now = during;
      final profile = winterProfile(clock: () => now)
        ..wallet = 73
        ..classicLevel = 18;
      final game = BalanceGame()
        ..start(winterChallenge: true, challengeDate: during);
      game.phase = GamePhase.over;
      game.won = true;
      game.completed = 10;
      now =
          WinterEvent.endsAt; // An already-started run may finish after expiry.
      profile.recordResult(game);
      profile.recordResult(game);
      expect(profile.ownedPlatforms, contains(PlatformStyle.candyCane));
      expect(profile.wallet, 73);
      expect(profile.classicLevel, 18);
      expect(profile.runs, 0);
      expect(profile.totalStars, 0);
      expect(profile.levelRecords, isEmpty);
      expect(profile.dailyRecords, isEmpty);
      await profile.saveEconomy();
      final restored = winterProfile(clock: () => now);
      await restored.load();
      expect(restored.selectPlatform(PlatformStyle.candyCane), isTrue);
      final target = winterProfile(clock: () => now);
      await ProgressBackup.restore(
        target,
        ProgressBackup.decode(
          ProgressBackup.encode(restored),
          testEconomy: false,
        ),
      );
      expect(target.ownedPlatforms, contains(PlatformStyle.candyCane));
      expect(target.selectedPlatform, PlatformStyle.candyCane);
    },
  );

  test(
    'losses and out-of-season start dates cannot unlock the challenge prize',
    () {
      for (final outside in [false, true]) {
        final profile = winterProfile();
        final game = BalanceGame()
          ..start(
            winterChallenge: true,
            challengeDate: outside ? WinterEvent.endsAt : during,
          );
        game.phase = GamePhase.over;
        game.won = outside;
        game.completed = outside ? 10 : 3;
        profile.recordResult(game);
        expect(
          profile.ownedPlatforms,
          isNot(contains(PlatformStyle.candyCane)),
        );
        expect(profile.levelRecords, isEmpty);
      }
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
    const Size(820, 1180),
  ]) {
    testWidgets(
      'winter event is usable at $size with reduced motion and large text',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final profile = winterProfile();
        await tester.pumpWidget(ArcadeApp(profile: profile));
        await pumpMotion(tester);
        expect(find.byKey(const ValueKey('winter-menu-snow')), findsOneWidget);
        await openEvent(tester);
        final gift = find.byKey(const ValueKey('winter-gift'));
        await tester.ensureVisible(gift);
        await tester.tap(gift);
        await pumpMotion(tester);
        expect(profile.ownedBalls, contains(BallCosmetic.snowGlobe));
        final play = find.byKey(const ValueKey('winter-play'));
        await tester.ensureVisible(play);
        await tester.pump();
        expect(play.hitTestable(), findsOneWidget);
        expect(tester.getSize(play).height, greaterThanOrEqualTo(48));
        await tester.tap(play);
        await pumpMotion(tester);
        final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
        expect(game.winterChallenge, isTrue);
        expect(game.cosmetic, BallCosmetic.snowGlobe);
        expect(game.platformStyle, PlatformStyle.candyCane);
        expect(game.levelStar, isNull);
        expect(find.byKey(const ValueKey('winter-menu-snow')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'holiday play, retry, win and equip leave Classic progress intact',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final profile = winterProfile()..controlMode = ControlMode.twoFinger;
      await tester.pumpWidget(ArcadeApp(profile: profile));
      await pumpMotion(tester);
      await openEvent(tester);
      final play = find.byKey(const ValueKey('winter-play'));
      await tester.ensureVisible(play);
      await tester.tap(play);
      await pumpMotion(tester);
      final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
      await completeEvent(tester, game);
      expect(find.byKey(const ValueKey('winter-result')), findsOneWidget);
      expect(find.byKey(const ValueKey('winter-reward')), findsOneWidget);
      expect(profile.totalStars, 0);
      expect(profile.classicLevel, 1);
      final equip = find.text('EQUIP CANDY CANE');
      await tester.ensureVisible(equip);
      await tester.tap(equip);
      await tester.pump();
      expect(profile.selectedPlatform, PlatformStyle.candyCane);
      final replay = find.text('PLAY AGAIN');
      await tester.ensureVisible(replay);
      await tester.tap(replay);
      await pumpMotion(tester);
      expect(game.winterChallenge, isTrue);
      expect(game.completed, 0);
      expect(game.lives, 3);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'an open menu removes the event automatically when the window ends',
    (tester) async {
      var now = WinterEvent.endsAt.subtract(const Duration(seconds: 10));
      final profile = winterProfile(clock: () => now);
      await tester.pumpWidget(ArcadeApp(profile: profile));
      await pumpMotion(tester);
      expect(find.byKey(const ValueKey('winter-event-button')), findsOneWidget);
      expect(find.byKey(const ValueKey('winter-menu-snow')), findsOneWidget);
      now = WinterEvent.endsAt;
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(find.byKey(const ValueKey('winter-event-button')), findsNothing);
      expect(find.byKey(const ValueKey('winter-menu-snow')), findsNothing);
      final dynamic state = tester.state(find.byType(GameScreen));
      state.start(GameMode.classic, winterChallenge: true);
      final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
      expect(game.winterChallenge, isFalse);
      expect(game.waitingForInput, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('earned holiday gear stays in the shop after event expiry', (
    tester,
  ) async {
    final profile = winterProfile(clock: () => WinterEvent.endsAt)
      ..ownedBalls.add(BallCosmetic.snowGlobe)
      ..ownedPlatforms.add(PlatformStyle.candyCane)
      ..selectedBall = BallCosmetic.snowGlobe
      ..selectedPlatform = PlatformStyle.candyCane;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BallShop(profile: profile)),
      ),
    );
    await pumpMotion(tester);
    expect(find.text('Snow Globe'), findsOneWidget);
    expect(find.text('Candy Cane'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
