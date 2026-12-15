import 'support/tooltip_finder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/main.dart';
import 'package:balance_arcade/ball_shop.dart';
import 'package:balance_arcade/mode_carousel.dart';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/premium_menu.dart';
import 'package:balance_arcade/rewards.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'start_flow_test.dart' show launch, contact, controller, expectOwned;
import 'support/mode_navigation.dart';

ModeCarouselState carousel(WidgetTester tester) =>
    tester.state(find.byType(ModeCarousel));

/// A horizontal drag across the menu, which used to page worlds and now must
/// leave the selected world in place.
Future<void> swipe(
  WidgetTester tester, {
  bool forward = true,
  Offset? from,
}) async {
  final board = find.byType(PivotBoard);
  await tester.dragFrom(
    from ??
        (tester.widget<PivotBoard>(board).game.boardTilt
            ? tester.getCenter(
                find.byKey(const ValueKey('selected-mode-title')),
              )
            : tester.getCenter(board)),
    Offset(forward ? -230 : 230, 0),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  testWidgets(
    'buttons pick every world, swipes never do, and previews never simulate',
    (tester) async {
      final game = await launch(tester, ControlMode.twoFinger);
      await tester.pump(const Duration(milliseconds: 700));
      expect(
        tester
            .widget<PageView>(find.byType(PageView))
            .childrenDelegate
            .estimatedChildCount,
        arcadeModes.length,
      );
      for (var index = 0; index < arcadeModes.length; index++) {
        await selectWorld(tester, index);
        expect(carousel(tester).page, closeTo(index.toDouble(), .001));
        expect(game.mode, arcadeModes[index]);
        expect(game.waitingForInput, isTrue);
        expect(game.elapsed, 0);
        expect(game.score, 0);
        expect(game.level, 1);
        expect(tester.getCenter(find.byType(PivotBoard)).dx, closeTo(160, .01));
        // The selector keeps its order and marks exactly one active world.
        for (var other = 0; other < arcadeModes.length; other++) {
          expect(find.byKey(ValueKey('mode-$other')), findsOneWidget);
          final rect = tester.getRect(find.byKey(ValueKey('mode-$other')));
          final active = tester.getRect(find.byKey(ValueKey('mode-$index')));
          if (other != index) {
            expect(active.width, greaterThan(rect.width * 1.4));
            expect(active.height, greaterThan(rect.height));
          }
          if (other > 0) {
            final previous = tester.getRect(
              find.byKey(ValueKey('mode-${other - 1}')),
            );
            expect(rect.left - previous.right, closeTo(8, .01));
          }
          expect(
            tester
                .widget<MenuModeTile>(find.byKey(ValueKey('mode-$other')))
                .selected,
            other == index,
          );
        }
        final serial = game.runSerial, epoch = game.inputEpoch;
        await tester.tap(find.byKey(ValueKey('mode-$index')));
        await tester.pump();
        expect(game.runSerial, serial);
        expect(game.inputEpoch, epoch);
        // Daily lives in the bottom bar, beside Shop and Achievements.
        final daily = tester.getRect(find.byKey(const ValueKey('mode-daily')));
        final shop = tester.getRect(find.byKey(const ValueKey('board-shop')));
        expect(daily.center.dy, closeTo(shop.center.dy, .5));
        expect(daily.right, lessThanOrEqualTo(shop.left + .5));
        for (final forward in [true, false]) {
          await swipe(tester, forward: forward);
          expect(carousel(tester).page, closeTo(index.toDouble(), .001));
          expect(game.mode, arcadeModes[index]);
        }
        expect(tester.takeException(), isNull);
      }
      // The new choice expands through intermediate widths, pushing its
      // neighbors rather than snapping or drawing over their hit targets.
      final resting = tester
          .getSize(find.byKey(const ValueKey('mode-1')))
          .width;
      await tester.tap(find.byKey(const ValueKey('mode-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final growing = tester
          .getSize(find.byKey(const ValueKey('mode-1')))
          .width;
      expect(growing, greaterThan(resting));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.getSize(find.byKey(const ValueKey('mode-1'))).width,
        greaterThan(growing),
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a mode tile chooses its world and waits for Play', (
    tester,
  ) async {
    final game = await launch(tester, ControlMode.oneFinger);
    expect(game.mode, GameMode.infinite);
    await selectWorld(tester, 2);
    expect(game.mode, GameMode.merge2048);
    expect(game.waitingForInput, isTrue);
    expect(find.byKey(const ValueKey('start-control-prompt')), findsNothing);
    expect(find.text('Number Merge'), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-play')), findsOneWidget);
    // Classic shows its level list before anything starts.
    await selectWorld(tester, 1);
    expect(game.mode, GameMode.classic);
    expect(find.byKey(const ValueKey('start-control-prompt')), findsNothing);
    expect(
      find.byKey(const ValueKey('choose-level')).hitTestable(),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the menu reopens on the mode played last', (tester) async {
    final first = await launch(tester, ControlMode.oneFinger);
    await selectWorld(tester, 1);
    await startWorld(tester);
    expect(first.mode, GameMode.classic);
    expect(first.waitingForInput, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    final reloaded = PlayerProfile();
    await reloaded.load();
    expect(reloaded.lastPlayedMode, GameMode.classic);
    await tester.pumpWidget(ArcadeApp(profile: reloaded..sound = false));
    await tester.pump();
    final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
    expect(game.mode, GameMode.classic);
    expect(game.waitingForInput, isTrue);
    expect(find.byKey(const ValueKey('choose-level')), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-1')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the Daily tile opens the daily challenge', (tester) async {
    await launch(tester, ControlMode.oneFinger);
    await tester.tap(find.byKey(const ValueKey('mode-daily')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      find.byKey(const ValueKey('mode-daily')).hitTestable(),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final control in ControlMode.values) {
    for (var index = 0; index < arcadeModes.length; index++) {
      testWidgets(
        '$control starts world $index with the same pointer and locks swipes',
        (tester) async {
          final game = await launch(tester, control);
          await selectWorld(tester, index);
          await armWorld(tester);
          expect(game.mode, arcadeModes[index]);
          final state = tester.state(controller(game.controlMode));
          final rect = tester.getRect(controller(game.controlMode));
          final epoch = game.inputEpoch, serial = game.runSerial;
          final left = game.left;
          final finger = await tester.startGesture(
            contact(tester, game),
            // Well clear of the pointer ids flutter_test assigns to the
            // swipes below, which are separate gestures of their own.
            pointer: 520,
          );
          await finger.moveBy(const Offset(5, -5));
          expect(game.waitingForInput, isFalse);
          expectOwned(game);
          await tester.pump(const Duration(milliseconds: 16));
          expect(game.left, lessThan(left));
          expect(game.inputEpoch, epoch);
          expect(game.runSerial, serial);
          expect(tester.state(controller(game.controlMode)), same(state));
          expect(
            tester.getRect(controller(game.controlMode)).width,
            greaterThanOrEqualTo(rect.width - .001),
          );
          // The original controller and another pointer cannot page while playing.
          await finger.moveBy(const Offset(-160, 0));
          expect(carousel(tester).page, index);
          expectOwned(game);
          // Restore the tilt before advancing physics.
          await finger.moveBy(const Offset(160, 0));
          await swipe(tester, from: const Offset(200, 130));
          expect(carousel(tester).page, index);
          expect(game.mode, arcadeModes[index]);
          expectOwned(game);
          await finger.up();
          await tester.tap(findTooltip('Pause'));
          await tester.pump();
          await tester.tap(find.text('BACK TO MENU'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump();
          expect(game.mode, arcadeModes[index]);
          expect(game.waitingForInput, isTrue);
          // The menu keeps the world just played on its Continue card.
          await swipe(tester, from: const Offset(200, 130));
          expect(carousel(tester).page, index);
          expect(find.byKey(ValueKey('mode-$index')), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets('continue worlds show saved levels and start them directly', (
    tester,
  ) async {
    final profile = PlayerProfile()
      ..sound = false
      ..haptics = false
      ..classicLevel = 18;
    for (var i = 1; i <= 17; i++) {
      profile.levelRecords[profile.recordKey(i, ControlMode.twoFinger)] =
          const LevelRecord(starMask: 7);
    }
    await profile.save();
    final loaded = PlayerProfile();
    await loaded.load();
    await tester.pumpWidget(ArcadeApp(profile: loaded));
    final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
    expect(
      game.infinite,
      isTrue,
    ); // Normal application opening always starts here.
    await selectWorld(tester, 1);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('mode-1')),
        matching: find.text('Level 18'),
      ),
      findsOneWidget,
    );
    expect(find.text('PLAY LEVEL 18'), findsOneWidget);
    await startWorld(tester);
    expect(game.level, 18);
    expect(game.waitingForInput, isFalse);
    final dynamic screen = tester.state(find.byType(GameScreen));
    screen.home();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await selectWorld(tester, 2);
    expect(find.text('Number Merge'), findsOneWidget);
    await startWorld(tester);
    expect(game.mode, GameMode.merge2048);
    expect(game.waitingForInput, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('menu drags change nothing, and the keyboard waits for Play', (
    tester,
  ) async {
    final game = await launch(tester, ControlMode.oneFinger);
    final finger = await tester.startGesture(const Offset(210, 112));
    await finger.moveBy(const Offset(-30, 0));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    expect(game.waitingForInput, isTrue);
    await finger.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(carousel(tester).page, 0);
    await swipe(tester, from: const Offset(220, 110));
    expect(game.mode, GameMode.infinite);
    await selectWorld(tester, 1);
    expect(game.mode, GameMode.classic);
    await armWorld(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
    expect(game.waitingForInput, isFalse);
    expect(game.leftInput, -1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'stale locked continue selection uses the nearest unlocked level',
    (tester) async {
      await tester.pumpWidget(
        ArcadeApp(profile: PlayerProfile()..classicLevel = 50),
      );
      await selectWorld(tester, 1);
      final game = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
      expect(game.level, 1);
      await startWorld(tester);
      expect(game.level, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final control in ControlMode.values) {
    testWidgets('$control ignores menu contacts until Play arms the board', (
      tester,
    ) async {
      final game = await launch(tester, control);
      final swipeFinger = await tester.startGesture(
        const Offset(220, 80),
        pointer: 61,
      );
      await swipeFinger.moveBy(const Offset(-110, 0));
      // Intentionally no pump: hit testing still sees the menu's widgets.
      final second = await tester.startGesture(
        contact(tester, game),
        pointer: 62,
      );
      await second.moveBy(const Offset(4, -5));
      expect(game.waitingForInput, isTrue);
      expect(game.controlHeld, isFalse);
      expect(game.pivotTargets, [null, null]);
      await second.up();
      await swipeFinger.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(game.mode, GameMode.infinite);
      expect(game.inputLocked, isTrue);
      await startWorld(tester);
      expect(game.waitingForInput, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final mode in [GameMode.infinite, GameMode.merge2048]) {
    testWidgets('$mode resumes only after a frozen three-second countdown', (
      tester,
    ) async {
      final game = await launch(tester, ControlMode.oneFinger);
      await selectWorld(tester, arcadeModes.indexOf(mode));
      await startWorld(tester);
      final pauseButton = find.byKey(const ValueKey('board-pause'));
      await tester.tap(pauseButton);
      await tester.pump();
      final elapsed = game.elapsed;
      final camera = game.cameraOffset;
      final ball = game.ballX;
      final score = game.score;
      final countdown = find.byKey(const ValueKey('resume-countdown'));
      await tester.tap(find.text('RESUME RUN'));
      await tester.pump();
      for (final seconds in [3, 2, 1]) {
        expect(tester.widget<Text>(countdown).data, '$seconds');
        expect(game.paused, isTrue);
        expect(game.elapsed, elapsed);
        expect(game.cameraOffset, camera);
        expect(game.ballX, ball);
        expect(game.score, score);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
        expect(game.canControl, isFalse);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(countdown, findsNothing);
      expect(game.paused, isFalse);
      await tester.pump(const Duration(milliseconds: 50));
      expect(game.elapsed, greaterThan(elapsed));

      await tester.tap(pauseButton);
      await tester.pump();
      await tester.tap(find.text('RESUME RUN'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(game.paused, isTrue);
      expect(countdown, findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(find.text('RESUME RUN'));
      await tester.pump();
      expect(tester.widget<Text>(countdown).data, '3');
      // Disposing during the countdown must cancel the pending resume.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  }

  for (var index = 0; index < arcadeModes.length; index++) {
    testWidgets('a paused run restarts in world $index', (tester) async {
      final game = await launch(tester, ControlMode.oneFinger);
      await selectWorld(tester, index);
      await startWorld(tester);
      expect(game.waitingForInput, isFalse);
      final serial = game.runSerial;
      await tester.tap(findTooltip('Pause'));
      await tester.pump();
      expect(game.paused, isTrue);
      await tester.tap(find.text('RESTART RUN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(game.mode, arcadeModes[index]);
      expect(game.runSerial, greaterThan(serial));
      expect(game.paused, isFalse);
      expect(game.score, 0);
      // A restarted run is a fresh one, not a resumed clock.
      expect(game.elapsed, lessThan(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the waiting board opens the gear shop, a run hides it', (
    tester,
  ) async {
    final game = await launch(tester, ControlMode.oneFinger);
    const shop = ValueKey('board-shop');
    expect(find.byKey(shop), findsOneWidget);
    await tester.tap(find.byKey(shop));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BallShop), findsOneWidget);
    await tester.tap(findTooltip('Done shopping'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BallShop), findsNothing);
    await startWorld(tester);
    await tester.pump(const Duration(milliseconds: 600));
    expect(game.waitingForInput, isFalse);
    expect(find.byKey(shop), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'large text and reduced motion retain accessible mode navigation',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final game = await launch(tester, ControlMode.analog);
      for (var index = 1; index < arcadeModes.length; index++) {
        await selectWorld(tester, index);
        expect(game.mode, arcadeModes[index]);
        expect(carousel(tester).page, index);
        expect(tester.takeException(), isNull);
      }
      expect(
        tester.getSemantics(find.byKey(const ValueKey('mode-0'))),
        matchesSemantics(
          label: 'Choose Infinite, Endless',
          hasSelectedState: true,
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('mode-2'))),
        matchesSemantics(
          label: 'Choose Number Merge, New',
          hasSelectedState: true,
          isSelected: true,
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
