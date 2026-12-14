import 'support/mode_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/merge.dart';
import 'package:balance_arcade/merge_difficulty.dart';
import 'dart:math' as math;
import 'package:balance_arcade/board_painter.dart';
import 'package:balance_arcade/main.dart';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/merge_widgets.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

MergeRun emptyRun({int seed = 1}) => MergeRun(seed: seed)
  ..orbs.clear()
  ..gates.clear();

void clearStream(BalanceGame game) {
  game.mergeRun.orbs.clear();
  game.mergeRun.gates.clear();
}

List<int> fullSnake() =>
    List.generate(MergeRun.maxSegments, (i) => 1 << (MergeRun.maxSegments - i));

/// The generated geometry a carousel preview shows for [mode].
List<double> layoutOf(BalanceGame game, GameMode mode) => switch (mode) {
  GameMode.merge2048 => [
    for (final orb in game.mergeRun.orbs) ...[orb.x, orb.y, orb.value + .0],
  ],
  _ => [
    for (final hole in game.board) ...[hole.x, hole.y],
  ],
};

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  test('every waiting carousel board matches the baked layout, then varies', () {
    for (final mode in [GameMode.merge2048, GameMode.infinite]) {
      // The bake tool renders seed 711; a live engine has consumed unknown
      // randomness by the time the player swipes back to the mode.
      final baked = BalanceGame(seed: 711)
        ..start(gameMode: mode, waitForInput: true);
      final used = BalanceGame(seed: 4242)
        ..start(gameMode: GameMode.infinite, waitForInput: true)
        ..start(gameMode: GameMode.classic, levelNumber: 7)
        ..start(gameMode: mode, waitForInput: true);
      expect(layoutOf(used, mode), layoutOf(baked, mode), reason: '$mode');
      // The run itself is not the preview: the first touch draws a new course.
      final varied = <List<double>>{};
      for (final seed in [1, 2, 3, 4]) {
        final game = BalanceGame(seed: seed)
          ..start(gameMode: mode, waitForInput: true)
          ..beginInput();
        varied.add(layoutOf(game, mode));
      }
      expect(varied.length, greaterThan(1), reason: '$mode');
    }
  });

  test('descending tail cascades to 64 with another 2', () {
    final run = emptyRun()..segments.insert(0, 32);
    for (final value in [16, 8, 4]) {
      run.collect(value);
      expect(run.head, 32);
      expect(run.segmentX(180, 0), 180);
    }
    expect(run.segments, [32, 16, 8, 4, 2]);
    for (var i = 1; i < run.segments.length; i++) {
      expect(run.segmentX(180, i), 180);
      expect(run.segmentY(300, i), greaterThan(run.segmentY(300, i - 1)));
      expect(run.segmentRadius(i), lessThan(run.segmentRadius(i - 1)));
    }
    run.collect(2);
    expect(run.segments, [64]);
    expect(run.lastChain, 5);
    expect(run.lastMergeScore, 124);
    expect(run.score, 124);
    expect(run.ended, false);
  });
  test(
    'matching any number merges across the snake, not only the smallest',
    () {
      final run = emptyRun();
      run.segments
        ..clear()
        ..addAll([64, 32, 16, 2]);
      expect(run.canMerge(32), true);
      expect(run.canMerge(8), false);
      run.collect(32);
      expect(run.segments, [128, 16, 2]);
      expect(run.head, 128);
      expect(run.tail, 2);
      expect(run.lastChain, 2);
      expect(run.score, 192);
    },
  );
  test('4 leads and a smaller 2 attaches below before merging to 8', () {
    final run = emptyRun()..collect(2);
    run.collect(2);
    expect(run.segments, [4, 2]);
    expect(run.segmentY(300, 0), 300);
    expect(run.segmentY(300, 1), greaterThan(300));
    run.collect(2);
    expect(run.segments, [8]);
    expect(run.lastMergeScore, 12);
  });
  test('every length grows downward with the biggest at the head', () {
    final run = emptyRun();
    for (var count = 1; count <= MergeRun.maxSegments; count++) {
      run.segments
        ..clear()
        ..addAll(List.generate(count, (i) => 1 << (count - i)));
      for (var i = 0; i < count; i++) {
        expect(run.segmentX(180, i), 180);
        expect(run.segmentY(200, i), 200 + i * run.spacing);
      }
      expect(run.head, 1 << count);
      expect(run.length, lessThanOrEqualTo(MergeRun.platformWidth));
      expect(run.minHeadX, lessThanOrEqualTo(run.maxHeadX));
    }
  });
  test('long snakes compress and never lose to platform capacity', () {
    final run = emptyRun();
    run.segments
      ..clear()
      ..add(32768);
    for (var value = 16384; value >= 2; value ~/= 2) {
      run.collect(value);
      expect(run.ended, false);
      expect(run.minHeadX, lessThanOrEqualTo(run.maxHeadX));
    }
    expect(run.segments.length, 15);
    expect(run.length, lessThanOrEqualTo(MergeRun.platformWidth));
    run.collect(2);
    expect(run.segments, [65536]);
  });
  test('matching 2 rescues a full snake into 8192 without a win stop', () {
    final run = emptyRun();
    run.segments
      ..clear()
      ..addAll(fullSnake());
    run.collect(2);
    expect(run.segments, [8192]);
    expect(run.lastChain, 12);
    expect(run.ended, false);
  });
  test('turns propagate down the tail and settle when the head stops', () {
    final run = emptyRun();
    run.segments
      ..clear()
      ..addAll([32, 16, 8, 4, 2]);
    run.step(1 / 60, 180, 100, 180, 100);
    run.step(1 / 60, 180, 100, 192, 100);
    expect(run.segmentX(192, 1), lessThan(192));
    expect(run.segmentX(192, 1), greaterThan(run.segmentX(192, 4)));
    for (var i = 0; i < 180; i++) {
      run.orbs.clear();
      run.step(1 / 60, 192, 100, 192, 100);
    }
    expect(run.segmentX(192, 4), closeTo(192, .01));
    run.collect(2);
    expect(run.segments, [64]);
    run.step(1 / 60, 90, 100, 90, 100);
    run.collect(2);
    expect(run.segmentX(90, 1), 90);
  });
  test('tail motion stays bounded at both edges and after a reversal', () {
    final run = emptyRun();
    run.segments
      ..clear()
      ..addAll(fullSnake());
    for (final x in [32.0, 328.0, 32.0]) {
      run.step(1 / 60, 180, 100, x, 100);
      for (var i = 1; i < run.segments.length; i++) {
        expect(
          run.segmentX(x, i),
          inInclusiveRange(run.minHeadX, run.maxHeadX),
        );
        expect(
          (run.segmentX(x, i) - run.segmentX(x, i - 1)).abs(),
          lessThanOrEqualTo(run.spacing * .65 + .001),
        );
      }
    }
  });
  for (final control in ControlMode.values) {
    test(
      'growing and merging a tail never lifts the platform with $control',
      () {
        final g = BalanceGame()
          ..setControlMode(control)
          ..start(gameMode: GameMode.merge2048);
        clearStream(g);
        g.left = g.right = 526;
        g.mergeRun.segments[0] = 32768;
        final headY = g.ballY;
        final serial = g.runSerial, epoch = g.inputEpoch;
        for (var value = 16384; value >= 2; value ~/= 2) {
          clearStream(g);
          final count = g.mergeRun.segments.length;
          g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, value));
          g.step(1 / 120);
          expect(g.mergeRun.segments, hasLength(count + 1));
          expect(g.maxPivot, 526);
          expect(g.left, 526);
          expect(g.right, 526);
          expect(g.ballY, headY);
          expect(g.finished, isFalse);
        }
        expect(g.mergeRun.segments.length, greaterThan(MergeRun.maxSegments));
        clearStream(g);
        g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, 2));
        g.step(1 / 120);
        expect(g.mergeRun.segments, [65536]);
        expect(g.left, 526);
        expect(g.right, 526);
        expect(g.ballY, headY);
        expect(g.runSerial, serial);
        expect(g.inputEpoch, epoch);
        expect(g.canControl, isTrue);
      },
    );
  }
  test(
    'offscreen tails do not shift the viewport or platform touch targets',
    () {
      for (final control in ControlMode.values) {
        for (final size in [const Size(320, 300), const Size(390, 580)]) {
          final g = BalanceGame()
            ..setControlMode(control)
            ..start(gameMode: GameMode.merge2048);
          clearStream(g);
          final before = BoardViewport.forGame(size, g, fillWidth: 1);
          final leftGrip = before.project(Offset(20, g.left));
          final rightGrip = before.project(Offset(340, g.right));
          g.mergeRun.segments
            ..clear()
            ..addAll(fullSnake());
          g.step(1 / 120);
          final after = BoardViewport.forGame(size, g, fillWidth: 1);
          expect(after.offset, before.offset);
          expect(after.scale, before.scale);
          expect(after.project(Offset(20, g.left)), leftGrip);
          expect(after.project(Offset(340, g.right)), rightGrip);
          final run = g.mergeRun;
          final tailBottom = after.project(
            Offset(
              g.ballX,
              run.segmentY(g.ballY, run.segments.length - 1) +
                  run.segmentRadius(run.segments.length - 1),
            ),
          );
          expect(tailBottom.dy, greaterThan(size.height));
          final head = after.project(Offset(g.ballX, g.ballY));
          expect(head.dy, inInclusiveRange(0, size.height));
          expect(g.finished, isFalse);
        }
      }
    },
  );
  test('large number labels use binary thousands and millions', () {
    for (final entry in {
      2: '2',
      512: '512',
      1024: '1k',
      2048: '2k',
      4096: '4k',
      524288: '512k',
      1048576: '1m',
      2097152: '2m',
      1073741824: '1b',
    }.entries) {
      expect(formatMergeNumber(entry.key), entry.value);
    }
  });
  test(
    'opening waves are safe, separated and have reachable matching food',
    () {
      for (var seed = 0; seed < 40; seed++) {
        final run = MergeRun(seed: seed);
        expect(run.orbs.length, 9);
        for (var row = 0; row < 3; row++) {
          final wave = run.orbs.skip(row * 3).take(3).toList();
          expect(wave[0].value, run.tail);
          expect(wave[1].value, lessThanOrEqualTo(run.head));
          expect(wave[2].value, lessThanOrEqualTo(run.head));
          expect(wave[0].x, inInclusiveRange(run.minHeadX, run.maxHeadX));
          for (var a = 0; a < 3; a++) {
            for (var b = a + 1; b < 3; b++) {
              expect((wave[a].x - wave[b].x).abs(), greaterThanOrEqualTo(60));
            }
          }
        }
        for (var i = 0; i < 200; i++) run.step(.1, -100, -100, -100, -100);
        expect(run.ended, false);
        expect(run.orbs.length, lessThan(22));
      }
    },
  );
  test(
    'danger ramps earlier and later waves still retain a safe tail match',
    () {
      for (final head in [2, 4, 8, 16, 32, 64, 128, 256, 1024]) {
        final run = emptyRun(seed: head)
          ..highest = head
          ..segments[0] = head;
        var dangerous = 0, secondaryDangerous = 0;
        const waves = 600;
        for (var i = 0; i < waves; i++) {
          run.orbs.clear();
          run.step(
            MergeDifficulty.waveSpacing / run.speed + 1e-8,
            -1000,
            -1000,
            -1000,
            -1000,
          );
          expect(run.orbs, hasLength(3));
          expect(run.orbs[0].value, run.tail);
          if (run.orbs[1].value > head) secondaryDangerous++;
          if (run.orbs[2].value > head) dangerous++;
        }
        final expected = switch (head) {
          2 => 0.0,
          4 => 1 / 3,
          8 => 2 / 3,
          _ => 1.0,
        };
        expect(dangerous / waves, closeTo(expected, .07), reason: 'head $head');
        final secondaryExpected = switch (head) {
          2 || 4 || 8 || 16 || 32 => 0.0,
          64 => .15,
          128 => .3,
          _ => .45,
        };
        expect(
          secondaryDangerous / waves,
          closeTo(secondaryExpected, .07),
          reason: 'head $head',
        );
      }
    },
  );
  test('safe secondary food offers matches and gaps among later dangers', () {
    final run = emptyRun(seed: 81)..highest = 2048;
    run.segments
      ..clear()
      ..addAll([2048, 128, 8, 2]);
    var matches = 0, safeFood = 0;
    for (var i = 0; i < 600; i++) {
      run.orbs.clear();
      run.step(
        MergeDifficulty.waveSpacing / run.speed + 1e-8,
        -1000,
        -1000,
        -1000,
        -1000,
      );
      expect(run.orbs.first.value, 2);
      final food = run.orbs[1].value;
      if (food <= run.head) {
        safeFood++;
        if (run.canMerge(food)) matches++;
      }
    }
    expect(safeFood, inExclusiveRange(270, 390));
    expect(matches / safeFood, inExclusiveRange(.5, .75));
  });
  test(
    'random merge sequences conserve value and leave unique descending powers',
    () {
      final random = math.Random(741);
      for (var seed = 0; seed < 50; seed++) {
        final run = emptyRun(seed: seed);
        for (var pickup = 0; pickup < 200; pickup++) {
          final value =
              1 << (1 + random.nextInt(math.min(16, run.head.bitLength - 1)));
          final before = run.segments.fold<int>(0, (sum, v) => sum + v);
          final oldScore = run.score;
          run.collect(value);
          expect(run.ended, isFalse);
          expect(
            run.segments.fold<int>(0, (sum, v) => sum + v),
            before + value,
          );
          expect(run.score - oldScore, run.lastMergeScore);
          expect(run.segments.toSet().length, run.segments.length);
          for (var i = 0; i < run.segments.length; i++) {
            final v = run.segments[i];
            expect(v & (v - 1), 0);
            if (i > 0) expect(v, lessThan(run.segments[i - 1]));
          }
        }
        final before = List<int>.of(run.segments), score = run.score;
        run.collect(run.head * 2);
        expect(run.ended, isTrue);
        expect(run.segments, before);
        expect(run.score, score);
      }
    },
  );
  test(
    'wave timing and positions do not drift with different frame partitions',
    () {
      final runs = <MergeRun>[];
      for (final dt in [.01, .1, 1.0, 20.0]) {
        final run = emptyRun(seed: 91)
          ..highest = 128
          ..segments[0] = 128;
        for (var i = 0; i < (20 / dt).round(); i++) {
          run.step(dt, -1000, -1000, -1000, -1000);
        }
        runs.add(run);
      }
      final expected = runs.first;
      for (final run in runs.skip(1)) {
        expect(run.orbs.length, expected.orbs.length);
        expect(run.spawnTime, closeTo(expected.spawnTime, 1e-7));
        for (var i = 0; i < run.orbs.length; i++) {
          expect(run.orbs[i].value, expected.orbs[i].value);
          expect(run.orbs[i].x, expected.orbs[i].x);
          expect(run.orbs[i].y, closeTo(expected.orbs[i].y, 1e-7));
        }
      }
    },
  );
  test('gate cooldown begins at swept contact, not at the frame start', () {
    final run = emptyRun()..segments[0] = 64;
    run.gates.add(
      MergeGate(32, y: 300 - (MergeRun.ballRadius + 3) - run.gateSpeed * .75),
    );
    run.step(1, 180, 300, 180, 300);
    expect(run.gatesPassed, 1);
    expect(
      run.gateCooldown,
      closeTo(MergeDifficulty.gateCooldownSeconds - .25, 1e-9),
    );
  });
  test('only the head collects; tail passes through dangerous numbers', () {
    final g = BalanceGame()..start(gameMode: GameMode.merge2048);
    clearStream(g);
    g.mergeRun.segments
      ..clear()
      ..addAll([16, 8, 4, 2]);
    g.left = g.right = 400;
    final ghostX = g.mergeRun.segmentX(g.ballX, 3);
    g.mergeRun.orbs.add(NumberOrb(ghostX, g.mergeRun.segmentY(g.ballY, 3), 32));

    g.step(1 / 120);
    expect(g.mergeRun.segments, [16, 8, 4, 2]);
    expect(g.mergeRun.orbs.length, 1);
    expect(g.finished, false);
    clearStream(g);
    g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, 2));
    g.step(1 / 120);
    expect(g.mergeRun.segments, [32]);
  });
  test(
    'equal and smaller numbers are safe; larger numbers end immediately',
    () {
      final run = emptyRun()..segments[0] = 8;
      run.collect(4);
      expect(run.segments, [8, 4]);
      run.collect(8);
      expect(run.segments, [16, 4]);
      final score = run.score;
      run.collect(32);
      expect(run.rejectedValue, 32);
      expect(run.score, score);
      expect(run.segments, [16, 4]);
    },
  );
  test('a merge before a later large pickup can make it safe', () {
    final run = emptyRun();
    run.orbs.addAll([NumberOrb(180, 470, 2), NumberOrb(180, 380, 4)]);
    run.step(1 / 120, 180, 520, 180, 320);
    expect(run.ended, false);
    expect(run.head, 8);
  });
  test('dangerous pickup stops all later pickups in a fast swipe', () {
    final run = emptyRun();
    run.orbs.addAll([NumberOrb(180, 470, 4), NumberOrb(180, 380, 2)]);
    run.step(1 / 120, 180, 520, 180, 320);
    expect(run.rejectedValue, 4);
    expect(run.collected, 0);
    expect(run.orbs.single.value, 2);
  });
  test(
    'gates require strictly more, including swept crossing in either direction',
    () {
      for (final head in [32, 64, 128]) {
        for (final upwards in [false, true]) {
          final run = emptyRun()..segments[0] = head;
          run.gates.add(MergeGate(64, y: 300));
          run.step(1 / 120, 180, upwards ? 400 : 200, 180, upwards ? 200 : 400);
          expect(run.ended, head <= 64);
          expect(run.gatesPassed, head > 64 ? 1 : 0);
        }
      }
    },
  );
  test(
    'descending gate reaches a stationary ball and checks the current head',
    () {
      final run = emptyRun()..segments[0] = 64;
      run.gates.add(MergeGate(64, y: 270));
      run.step(1, 180, 300, 180, 300);
      expect(run.failedGate, 64);
    },
  );
  test('pickups resolve before a later gate but not after an earlier gate', () {
    final run = emptyRun()..segments[0] = 64;
    run.orbs.add(NumberOrb(180, 450, 64));
    run.gates.add(MergeGate(64, y: 350));
    run.step(1 / 120, 180, 520, 180, 280);
    expect(run.head, 128);
    expect(run.gatesPassed, 1);
    final failed = emptyRun()..segments[0] = 64;
    failed.orbs.add(NumberOrb(180, 350, 64));
    failed.gates.add(MergeGate(64, y: 450));
    failed.step(1 / 120, 180, 520, 180, 280);
    expect(failed.failedGate, 64);
    expect(failed.collected, 0);
  });
  test('gates follow the current head and discard score backlogs', () {
    final run = emptyRun()..score = MergeRun.gateInterval - 1;
    run.segments[0] = 8192;
    run.step(.01, 180, 500, 180, 500);
    expect(run.gates, isEmpty);
    run.score = 50000; // A large chain crosses many old milestones.
    run.step(.01, 180, 500, 180, 500);
    expect(run.gates.single.requiredValue, 8192);
    expect(run.gates.single.scoreAt, 50000);
    run.score = 90000;
    run.segments[0] = 16384;
    run.step(.01, 180, 500, 180, 500);
    expect(run.gates.single.requiredValue, 8192); // Fixed once visible.
    run.gates.single.y = 500;
    run.step(.01, 180, 500, 180, 500);
    expect(run.gatesPassed, 1);
    expect(run.nextGateScore, 90000 + 16384);
    final cooldownSteps = (MergeDifficulty.gateCooldownSeconds * 10).ceil();
    for (var i = 0; i < cooldownSteps; i++) {
      run.orbs.clear();
      run.step(.1, 180, 500, 180, 500);
    }
    expect(run.gates, isEmpty); // No old gates to drain after cooldown.
    run.score = run.nextGateScore;
    run.step(.01, 180, 500, 180, 500);
    expect(run.gates.single.requiredValue, 16384);
  });
  test('fresh score cannot bypass the gate cooldown', () {
    final run = emptyRun()..score = MergeRun.gateInterval;
    run.segments[0] = 8192;
    run.step(.01, 180, 500, 180, 500);
    run.segments[0] = 16384;
    run.gates.single.y = 500;
    run.step(.01, 180, 500, 180, 500);
    run.score = run.nextGateScore;
    final cooldownSteps = (MergeDifficulty.gateCooldownSeconds * 10).round();
    for (var i = 0; i < cooldownSteps - 2; i++) {
      run.orbs.clear();
      run.step(.1, 180, 500, 180, 500);
    }
    expect(run.gates, isEmpty);
    for (var i = 0; i < 3; i++) {
      run.orbs.clear();
      run.step(.1, 180, 500, 180, 500);
    }
    expect(run.gates.single.requiredValue, 16384);
    expect(run.upcomingGateValue, 16384);
  });
  test('gate values catch up, double, and reset on a fresh run', () {
    expect(MergeRun.gateValueForHead(8192), 8192);
    expect(MergeRun.gateValueForHead(8192, previous: 4096), 8192);
    expect(MergeRun.gateValueForHead(65536, previous: 512), 65536);
    expect(MergeRun.gateValueForHead(2), 2);
    final fresh = emptyRun();
    expect(fresh.nextGateScore, MergeRun.gateInterval);
    expect(fresh.lastGateValue, 0);
    expect(fresh.gateCooldown, 0);
  });
  test('generated gates require growth and leave multiple waves to react', () {
    for (final head in [32, 64, 256, 4096, 65536]) {
      final run = emptyRun()
        ..highest = head
        ..score = MergeRun.gateInterval
        ..segments[0] = head;
      run.step(.01, 180, 440, 180, 440);
      final gate = run.gates.single;
      expect(gate.requiredValue, head);
      final reactionTime =
          (440 - MergeRun.ballRadius - 3 - gate.y) / run.gateSpeed;
      final waveTime = MergeDifficulty.waveSpacing / run.speed;
      expect(reactionTime, greaterThan(3));
      expect(reactionTime / waveTime, greaterThan(2.5));
      run.collect(head);
      expect(run.head, head * 2);
      gate.y = 440;
      run.step(.01, 180, 440, 180, 440);
      expect(run.gatesPassed, 1);
      expect(run.ended, isFalse);
    }
    final failed = emptyRun()
      ..highest = 64
      ..score = MergeRun.gateInterval
      ..segments[0] = 64;
    failed.step(.01, 180, 440, 180, 440);
    failed.gates.single.y = 440;
    failed.step(.01, 180, 440, 180, 440);
    expect(failed.failedGate, 64);
  });
  test(
    '2048 and later merges keep simulation, input, and records in one run',
    () async {
      final g = BalanceGame()..start(gameMode: GameMode.merge2048);
      clearStream(g);
      final p = PlayerProfile();
      g.mergeRun.segments
        ..clear()
        ..add(1024);
      final epoch = g.inputEpoch;
      final serial = g.runSerial;
      for (final value in [1024, 2048]) {
        g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, value));
        g.step(1 / 120);
        expect(g.finished, false);
        expect(g.won, false);
        expect(g.canControl, true);
        expect(g.event, GameEvent.merge);
        expect(g.inputEpoch, epoch);
        expect(g.runSerial, serial);
      }
      expect(g.mergeRun.head, 4096);
      expect(p.recordResult(g), false);
      expect(p.mergeRuns, 0);
      g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, g.mergeRun.head * 2));
      g.step(1 / 120);
      expect(g.finished, true);
      expect(g.lives, 0);
      expect(g.earnedStarMask, 0);
      p.recordResult(g);
      p.recordResult(g);
      expect(p.mergeRuns, 1);
      expect(p.mergeHighest, 4096);
      expect(p.mergeBest, 6144);
      expect(p.runs, 0);
      expect(p.totalStars, 0);
      await p.save();
      final restored = PlayerProfile();
      await restored.load();
      expect(restored.mergeBest, 6144);
      expect(restored.mergeHighest, 4096);
      expect(restored.mergeRuns, 1);
      g.start(gameMode: GameMode.merge2048);
      expect(g.mergeRun.segments, [2]);
      expect(g.mergeRun.ended, false);
      expect(g.score, 0);
    },
  );
  for (final control in ControlMode.values) {
    test('centered snake slides, tilts, and fits both ends with $control', () {
      final g = BalanceGame()
        ..setControlMode(control)
        ..start(gameMode: GameMode.merge2048);
      clearStream(g);
      g.mergeRun.segments
        ..clear()
        ..addAll([32, 16, 8, 4, 2]);
      g.left = 400;
      g.right = 470;
      g.controlPosition = .5;
      g.ballX = 230;
      g.velocity = 100;
      final before = g.ballX;
      g.step(.1);
      expect(g.ballX, greaterThan(before));
      expect(g.mergeRun.segmentX(g.ballX, 0), g.ballX);
      expect(
        g.ballY,
        closeTo(g.platformY(g.ballX) - MergeRun.ballRadius, .001),
      );
      // Collected segments never shorten the head's reach: it still travels to
      // either edge of the platform while the tail trails below.
      expect(g.mergeRun.minHeadX, MergeRun.platformLeft + MergeRun.ballRadius);
      expect(g.mergeRun.maxHeadX, MergeRun.platformRight - MergeRun.ballRadius);
      for (final direction in [-1, 1]) {
        g.ballX = direction < 0 ? g.mergeRun.minHeadX : g.mergeRun.maxHeadX;
        g.velocity = direction * 265;
        g.step(.1);
        final head = g.mergeRun.segmentX(g.ballX, 0);
        expect(head, g.ballX);
        expect(
          head - MergeRun.ballRadius,
          greaterThanOrEqualTo(MergeRun.platformLeft),
        );
        expect(
          head + MergeRun.ballRadius,
          lessThanOrEqualTo(MergeRun.platformRight),
        );
      }
    });
    test('food and gates pause, resume and reset together with $control', () {
      final g = BalanceGame()
        ..setControlMode(control)
        ..start(gameMode: GameMode.merge2048, levelNumber: 50);
      expect(g.board, isEmpty);
      expect(g.spiders, isEmpty);
      expect(g.specialHazards, isEmpty);
      expect(g.coins, isEmpty);
      g.mergeRun.gates.add(MergeGate(64, y: 100));
      g.setPaused(true);
      final foodY = g.mergeRun.orbs.first.y;
      final holeY = g.mergeRun.gates.first.y;
      g.step(.1);
      expect(g.mergeRun.orbs.first.y, foodY);
      expect(g.mergeRun.gates.first.y, holeY);
      g.setPaused(false);
      g.step(.1);
      expect(g.mergeRun.orbs.first.y, greaterThan(foodY));
      expect(g.mergeRun.gates.first.y, greaterThan(holeY));
      clearStream(g);
      g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, g.mergeRun.head * 2));
      g.step(1 / 120);
      expect(g.finished, true);
      expect(g.event, GameEvent.miss);
    });
  }
  testWidgets(
    'small phone keeps playing past 2048 and shows compact labels and loss',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      final p = PlayerProfile()
        ..tutorialSeen = true
        ..sound = false
        ..haptics = false
        ..controlMode = ControlMode.analog;
      await tester.pumpWidget(ArcadeApp(profile: p));

      await selectWorld(tester, 2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await startWorld(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(MergeStatus), findsOneWidget);
      final g = tester.widget<PivotBoard>(find.byType(PivotBoard)).game;
      expect(
        tester.getRect(find.byType(MergeStatus)).top,
        greaterThanOrEqualTo(24),
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('analog-left'))).bottom,
        lessThanOrEqualTo(544),
      );
      clearStream(g);
      g.mergeRun.segments
        ..clear()
        ..add(1024);
      g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, 1024));
      await tester.pump(const Duration(milliseconds: 30));
      expect(g.finished, false);
      expect(find.byType(MergeResult), findsNothing);
      expect(find.text('CONTINUE TO 4096'), findsNothing);
      expect(find.text('TOP 2k'), findsOneWidget);
      expect(find.text('MATCH 2k'), findsOneWidget);
      final elapsed = g.elapsed;
      await tester.pump(const Duration(milliseconds: 100));
      expect(g.elapsed, greaterThan(elapsed));
      g.mergeRun.segments
        ..clear()
        ..addAll(fullSnake());
      g.mergeRun.gates
        ..clear()
        ..add(MergeGate(g.mergeRun.head, y: g.ballY));
      await tester.pump(const Duration(milliseconds: 30));
      expect(g.finished, true);
      expect(find.text('Gate not cleared.'), findsOneWidget);
      await tester.tap(find.text('PLAY AGAIN'));
      await tester.pump(const Duration(milliseconds: 30));
      clearStream(g);
      g.mergeRun.orbs.add(NumberOrb(g.ballX, g.ballY, g.mergeRun.head * 2));
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.text('Number too large.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
