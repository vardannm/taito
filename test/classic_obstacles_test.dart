import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/levels.dart';
import 'package:flutter_test/flutter_test.dart';
import '../tool/classic_level_routes.dart';

void main() {
  test('all 20 expansion boards are registered, including the finale', () {
    expect(ClassicLevels.count, greaterThanOrEqualTo(100));
    expect(ClassicLevels.definition(100).name, 'The hundredth ascent');
    for (var level = 81; level <= 100; level++) {
      final stage = ClassicLevels.definition(level);
      expect(stage.bumpers.isNotEmpty || stage.gates.isNotEmpty, isTrue);
    }
  });

  test('expansion maintains the late campaign steering challenge', () {
    int blocked(int n) =>
        directApproachesWithTraps(ClassicLevels.definition(n));
    var previousChapter = 0, expansion = 0;
    for (var n = 81; n <= 100; n++) {
      final approaches = blocked(n);
      expect(approaches, greaterThanOrEqualTo(6), reason: 'Level $n');
      previousChapter += blocked(n - 20);
      expansion += approaches;
    }
    expect(expansion, greaterThanOrEqualTo(previousChapter));
  });

  test('route-choice targets have a buffered path around closed shutters', () {
    for (var level = 91; level <= 95; level++) {
      final stage = ClassicLevels.definition(level);
      for (final target in stage.holes.where((h) => h.target != 0)) {
        expect(
          routeToTarget(stage, target, gatesClosed: true, sideLaserRails: true),
          isNotNull,
          reason: 'Level $level, target ${target.target}',
        );
      }
    }
  });

  test('a swept approach hits the spring and preserves all hearts', () {
    final game = BalanceGame()..start(levelNumber: 81);
    game.setControlMode(ControlMode.twoFinger);
    final spring = game.bumpers.single;
    game.ballX = spring.x - spring.radius - BalanceGame.ballRadius - 0.5;
    game.left = game.right = spring.y + BalanceGame.ballRadius;
    game.velocity = 160;
    game.step(1 / 120);
    expect(game.event, GameEvent.bumper);
    expect(game.velocity, lessThan(0));
    expect(game.lastBumperX, spring.x);
    expect(game.lives, 3);
    expect(
      spring.contains(game.ballX, game.ballY, BalanceGame.ballRadius),
      isFalse,
    );
  });

  test('a fast drag rebounds from a shutter and crosses after it opens', () {
    final game = BalanceGame()..start(levelNumber: 86);
    game.setControlMode(ControlMode.twoFinger);
    final gate = game.gates.single;
    game.left = game.right = gate.y + 45;
    game.ballX = gate.x;
    game.grabPivot(0);
    game.grabPivot(1);
    game.dragPivot(0, -85);
    game.dragPivot(1, -85);
    expect(game.gateOpen(gate), isFalse);
    game.step(1 / 120);
    expect(game.ballY, closeTo(gate.y + 18, .2));
    expect(game.event, GameEvent.bumper);
    expect(game.lives, 3);
    game.holeTime = gate.period - gate.phase + .1;
    game.step(1 / 120);
    expect(game.gateOpen(gate), isTrue);
    expect(game.ballY, lessThan(gate.y));
  });

  test(
    'a closing gate waits for an occupied crossing and freezes on pause',
    () {
      final game = BalanceGame()..start(levelNumber: 86);
      final gate = game.gates.single;
      game.holeTime = (gate.openSeconds - gate.phase) % gate.period - .003;
      game.left = game.right = gate.y + BalanceGame.ballRadius;
      game.ballX = gate.x;
      expect(gate.warningAt(game.holeTime), isTrue);
      game.step(1 / 120);
      expect(gate.openAt(game.holeTime), isFalse);
      expect(game.gateOpen(gate), isTrue);
      game.setPaused(true);
      final time = game.holeTime;
      game.step(.1);
      expect(game.holeTime, time);
      game.setPaused(false);
      game.ballX = gate.x - gate.length / 2 - 45;
      game.step(1 / 120);
      expect(game.gateOpen(gate), isFalse);
      expect(game.lives, 3);
    },
  );
}
