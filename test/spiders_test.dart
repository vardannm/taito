import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/levels.dart';
import 'package:balance_arcade/level_picker.dart';
import 'package:balance_arcade/spiders.dart';
import 'game_test.dart' show placeAt, advance;

void main() {
  test(
    'authored target sequences are distinct, spread out and deterministic',
    () {
      for (var n = 2; n <= ClassicLevels.count; n++) {
        final a = ClassicLevels.build(n), b = ClassicLevels.build(n);
        final targets = a.where((h) => h.target > 0).toList()
          ..sort((a, b) => a.target.compareTo(b.target));
        expect(targets.length, 10);
        expect(a.map((h) => '${h.x}/${h.y}'), b.map((h) => '${h.x}/${h.y}'));
        expect(
          targets.map((h) => h.x).reduce(math.max) -
              targets.map((h) => h.x).reduce(math.min),
          greaterThan(150),
        );
        var up = 0, down = 0;
        for (var i = 1; i < targets.length; i++) {
          if (targets[i].y > targets[i - 1].y) {
            down++;
          } else {
            up++;
          }
          expect(
            math.sqrt(
              math.pow(targets[i].x - targets[i - 1].x, 2) +
                  math.pow(targets[i].y - targets[i - 1].y, 2),
            ),
            greaterThan(8.5 * (targets[i].size + targets[i - 1].size)),
            reason: 'Level $n: consecutive target openings do not overlap',
          );
        }
        // Level 20's authored rows teach the first roaming hole on a climb.
        if (n != 20) {
          expect(up, greaterThanOrEqualTo(2), reason: 'Level $n');
          expect(down, greaterThanOrEqualTo(2), reason: 'Level $n');
        }
      }
    },
  );
  test(
    'all twenty spider levels have safe marked territories and clear targets',
    () {
      for (var level = 31; level <= 50; level++) {
        final board = ClassicLevels.build(level),
            spiders = ClassicLevels.definition(
              level,
            ).spiders.map((s) => s.create()).toList();
        expect(
          spiders.length,
          level < 36
              ? 1
              : level < 43
              ? 2
              : 3,
          reason: 'Level $level',
        );
        expect(ClassicLevels.hasSafeRoutes(board, spiders), isTrue);
        for (final s in spiders) {
          for (final h in board.where((h) => h.target > 0)) {
            expect(
              math.sqrt(
                math.pow(s.homeX - h.x, 2) + math.pow(s.homeY - h.y, 2),
              ),
              greaterThanOrEqualTo(s.zoneRadius + 24),
            );
          }
        }
      }
      expect(ClassicLevels.definition(30).spiders, isEmpty);
    },
  );
  test(
    'slow patrol stays in territory, swept entry triggers pursuit, then contact kills',
    () {
      final s = BoardSpider(180, 250, 40);
      final startX = s.x, startY = s.y;
      for (var i = 0; i < 120; i++) {
        expect(s.step(1 / 120, 40, 500, 40, 500), isFalse);
      }
      expect(s.chasing, isFalse);
      expect(
        math.sqrt(math.pow(s.x - startX, 2) + math.pow(s.y - startY, 2)),
        inInclusiveRange(5, 10),
      );
      expect(s.step(1 / 120, 80, 290, 280, 290), isFalse);
      expect(s.chasing, isTrue);
      var eaten = false;
      for (var i = 0; i < 360 && !eaten; i++) {
        eaten = s.step(1 / 120, 280, 290, 280, 290);
      }
      expect(eaten, isTrue);
      s.reset();
      expect(s.chasing, isFalse);
      expect(s.time, 0);
    },
  );
  test(
    'a target calls off pursuit and a spider catch still costs one heart',
    () {
      final g = BalanceGame()..start(levelNumber: 31);
      final s = g.spiders.first;
      g.setPaused(true);
      advance(g, 2);
      expect(s.time, 0);
      g.setPaused(false);
      placeAt(g, Hole(s.zoneX - s.zoneRadius, s.zoneY));
      expect(s.chasing, isTrue);
      advance(g, .2);
      final hearts = g.lives;
      placeAt(g, g.activeHole!);
      expect(g.completed, 1);
      expect(g.phase, GamePhase.sinking);
      advance(g, .05);
      expect(s.chasing, isFalse);
      expect(s.returning, isTrue);
      advance(g, 1.5);
      expect(g.phase, GamePhase.playing);
      expect(g.lives, hearts);
      expect(g.misses, 0);
      expect(s.chasing, isFalse);
      expect(s.returning, isFalse);
      expect(s.time, greaterThan(1.5));
      final score = g.score;
      final hunter = BoardSpider(g.ballX, g.ballY, 40);
      g.spiders
        ..clear()
        ..add(hunter);
      g.step(1 / 120);
      // A catch costs one heart, like any other hazard, not the whole run.
      expect(g.finished, isFalse);
      expect(g.lives, hearts - 1);
      expect(g.phase, GamePhase.sinking);
      expect(g.ballScale, 0);
      expect(g.score, score);
      expect(g.caughtBySpider, isTrue);
      final misses = g.misses;
      advance(g, .3);
      expect(hunter.chasing, isFalse, reason: 'the catch calls off the chase');
      advance(g, 1.7);
      // The ball is back at the launch point.
      expect(g.misses, misses);
      expect(g.phase, GamePhase.playing);
      expect(g.caughtBySpider, isFalse);
      expect(g.ballScale, 1);
      // With one heart left, a catch ends the run.
      g.lives = 1;
      g.spiders
        ..clear()
        ..add(BoardSpider(g.ballX, g.ballY, 40));
      g.step(1 / 120);
      advance(g, 1);
      expect(g.finished, isTrue);
      expect(g.lives, 0);
      g.start(levelNumber: 31);
      expect(g.caughtBySpider, isFalse);
      expect(g.spiders.length, 1);
      g.start(gameMode: GameMode.infinite, levelNumber: 50);
      expect(g.spiders, isEmpty);
      g.start(gameMode: GameMode.practice, levelNumber: 50);
      expect(g.spiders, isEmpty);
    },
  );
  test('a lost heart calls off the chase and the spider walks home', () {
    final g = BalanceGame()..start(levelNumber: 31);
    final s = g.spiders.first;
    // The spider is chasing when the ball falls into a hole somewhere else.
    s.chasing = true;
    s.x += 60;
    g.board
      ..clear()
      ..add(Hole(g.ballX, g.ballY - 4));
    g.step(1 / 120);
    expect(g.phase, GamePhase.sinking);
    g.board.clear();
    advance(g, .3);
    expect(s.chasing, isFalse);
    expect(s.returning, isTrue);
    // It walks back instead of jumping, then resumes its patrol ring.
    advance(g, 3);
    expect(s.returning, isFalse);
    final ring = math.sqrt(
      math.pow(s.x - s.homeX, 2) + math.pow(s.y - s.homeY, 2),
    );
    expect(ring, closeTo(12, .5));
    expect(g.phase, GamePhase.playing);
  });

  test('fast crossing cannot skip the spider body', () {
    final s = BoardSpider(180, 250, 40);
    expect(s.step(1 / 120, 100, 250, 260, 250), isTrue);
  });
  for (final width in [320.0, 430.0, 800.0]) {
    testWidgets(
      'road reaches level 50 at width $width with large text',
      (tester) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        int? chosen;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 700),
                textScaler: const TextScaler.linear(1.4),
              ),
              child: Scaffold(
                body: LevelPicker(
                  selected: 50,
                  totalStars: 98,
                  onSelected: (n) => chosen = n,
                ),
              ),
            ),
          ),
        );
        expect(find.byType(SliverFixedExtentList), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('level-50')),
          300,
          scrollable: find.byType(Scrollable).last,
          maxScrolls: 100,
        );
        await tester.pump(const Duration(milliseconds: 200));
        await Scrollable.ensureVisible(
          tester.element(find.byKey(const ValueKey('level-50'))),
          alignment: .5,
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byKey(const ValueKey('level-50')));
        expect(chosen, 50);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
