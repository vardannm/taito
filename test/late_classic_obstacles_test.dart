import 'dart:math' as math;
import 'package:balance_arcade/classic_obstacles.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/hazards.dart';
import 'package:balance_arcade/levels.dart';
import 'package:flutter_test/flutter_test.dart';

// Bound every possible phase, rather than just sampling a few seconds. Circles
// fit a disc; straight sweeps and ovals fit a segment/box plus the drawn rim.
({double x, double y, double r, double dx, double dy}) envelope(
  double x,
  double y,
  double rim,
  HazardMotion? path,
  double rx,
  double ry,
) {
  return (
    x: x,
    y: y,
    r: rim + (path == HazardMotion.circle ? rx : 0),
    dx: path == HazardMotion.horizontal || path == HazardMotion.oval ? rx : 0,
    dy: path == HazardMotion.vertical || path == HazardMotion.oval ? ry : 0,
  );
}

void main() {
  for (var number = 80; number <= 100; number++) {
    test(
      'level $number moving and breathing holes stay separated at every phase',
      () {
        final level = ClassicLevels.definition(number);
        final paths = [
          for (final hole in level.holes)
            (
              animated: hole.animated,
              name: hole.target > 0
                  ? 'target ${hole.target}'
                  : 'trap (${hole.x}, ${hole.y})',
              bounds: envelope(
                hole.homeX,
                hole.homeY,
                Hole.openingRadius * (hole.pulse?.maxSize ?? hole.size) +
                    Hole.rimWidth,
                hole.motion?.path,
                hole.motion?.radiusX ?? 0,
                hole.motion?.radiusY ?? 0,
              ),
            ),
          for (final wave in level.hazards.where(
            (w) => w.kind == HazardKind.movingHole,
          ))
            (
              animated: true,
              name:
                  'roaming hole (${wave.positions.first.x}, ${wave.positions.first.y})',
              bounds: envelope(
                wave.positions.first.x,
                wave.positions.first.y,
                14,
                wave.motion,
                wave.radiusX,
                wave.radiusY,
              ),
            ),
        ];
        for (var i = 0; i < paths.length; i++) {
          for (var j = i + 1; j < paths.length; j++) {
            if (!paths[i].animated && !paths[j].animated) continue;
            final a = paths[i].bounds, b = paths[j].bounds;
            final dx = math.max(0.0, (a.x - b.x).abs() - a.dx - b.dx);
            final dy = math.max(0.0, (a.y - b.y).abs() - a.dy - b.dy);
            expect(
              math.sqrt(dx * dx + dy * dy) - a.r - b.r,
              greaterThanOrEqualTo(1.0),
              reason: '${paths[i].name} overlaps ${paths[j].name}',
            );
          }
        }
        // Leave a landing strip around the solid bar and its eight-unit recoil.
        // This also keeps growing rims and moving traps out of the bar itself.
        for (final gate in level.gates) {
          for (final path in paths.take(level.holes.length)) {
            final hole = path.bounds;
            final dx = math.max(
              0.0,
              (hole.x - gate.x).abs() -
                  hole.dx -
                  (gate.vertical ? 0 : gate.length / 2),
            );
            final dy = math.max(
              0.0,
              (hole.y - gate.y).abs() -
                  hole.dy -
                  (gate.vertical ? gate.length / 2 : 0),
            );
            expect(
              math.sqrt(dx * dx + dy * dy) - hole.r - 11,
              greaterThanOrEqualTo(3),
              reason: '${path.name} crowds the bar rebound',
            );
          }
        }
      },
    );
  }

  BalanceGame gateBoard() {
    final game = BalanceGame()..start(levelNumber: 86);
    game.setControlMode(ControlMode.twoFinger);
    game.board.clear();
    game.spiders.clear();
    game.specialHazards.clear();
    game.coins.clear();
    return game;
  }

  for (final side in [-1.0, 1.0]) {
    test(
      'closed horizontal bar rebounds toward the $side end without taking a heart',
      () {
        final game = gateBoard();
        final gate = game.gates.single;
        game.ballX = gate.x + side * 35;
        game.left = game.right = gate.y + 45;
        game.grabPivot(0);
        game.grabPivot(1);
        game.dragPivot(0, -85);
        game.dragPivot(1, -85);
        game.step(1 / 120);
        expect(game.gateOpen(gate), isFalse);
        expect(game.event, GameEvent.bumper);
        expect(game.velocity.sign, side);
        expect(
          game.ballY,
          greaterThan(
            gate.y + ClassicGate.thickness / 2 + BalanceGame.ballRadius + 6,
          ),
        );
        expect(game.lives, 3);
        expect(
          gate.contains(game.ballX, game.ballY, BalanceGame.ballRadius),
          isFalse,
        );
        final firstHit = game.lastBumperAt;
        game.step(1 / 120);
        expect(
          game.lastBumperAt,
          firstHit,
          reason: 'held drag must not retrigger every frame',
        );
        game.setPaused(true);
        final snapshot = (
          game.ballX,
          game.ballY,
          game.velocity,
          game.holeTime,
          game.lastBumperAt,
        );
        game.step(.1);
        expect((
          game.ballX,
          game.ballY,
          game.velocity,
          game.holeTime,
          game.lastBumperAt,
        ), snapshot);
      },
    );
  }

  test('an open shutter permits the same swept lift with no rebound', () {
    final game = gateBoard();
    final gate = game.gates.single;
    game.holeTime = gate.period - gate.phase + .1;
    game.ballX = gate.x;
    game.left = game.right = gate.y + 45;
    game.grabPivot(0);
    game.grabPivot(1);
    game.dragPivot(0, -85);
    game.dragPivot(1, -85);
    game.step(1 / 120);
    expect(game.gateOpen(gate), isTrue);
    expect(game.ballY, lessThan(gate.y));
    expect(game.lastBumperAt, -99);
    expect(game.lives, 3);
  });

  test('vertical bars reflect a sideways approach in both directions', () {
    for (final direction in [-1.0, 1.0]) {
      final game = BalanceGame()..start(levelNumber: 88);
      game.setControlMode(ControlMode.twoFinger);
      game.board.clear();
      game.spiders.clear();
      game.specialHazards.clear();
      final gate = game.gates.firstWhere((g) => g.vertical);
      game.holeTime = (gate.openSeconds + .2 - gate.phase) % gate.period;
      game.left = game.right = gate.y + BalanceGame.ballRadius;
      game.ballX =
          gate.x -
          direction * (ClassicGate.thickness / 2 + BalanceGame.ballRadius + .5);
      game.velocity = direction * 160;
      game.step(1 / 120);
      expect(game.event, GameEvent.bumper);
      expect(game.velocity.sign, -direction);
      expect(game.lives, 3);
      expect(
        gate.contains(game.ballX, game.ballY, BalanceGame.ballRadius),
        isFalse,
      );
    }
  });

  test('replay resets the bar rebound cooldown', () {
    final game = gateBoard();
    void hit() {
      final gate = game.gates.single;
      game.ballX = gate.x;
      game.left = game.right = gate.y + 45;
      game.grabPivot(0);
      game.grabPivot(1);
      game.dragPivot(0, -85);
      game.dragPivot(1, -85);
      game.step(1 / 120);
      expect(game.event, GameEvent.bumper);
    }

    hit();
    game.start(levelNumber: 86);
    game.setControlMode(ControlMode.twoFinger);
    game.board.clear();
    hit();
  });

  test('the first spring bar has a safe real-board approach and rebound', () {
    final game = BalanceGame()..start(levelNumber: 86);
    game.setControlMode(ControlMode.twoFinger);
    final gate = game.gates.single;
    game.ballX = gate.x - 10;
    game.left = game.right = gate.y + 45;
    game.grabPivot(0);
    game.grabPivot(1);
    game.dragPivot(0, -85);
    game.dragPivot(1, -85);
    game.step(1 / 120);
    expect(game.event, GameEvent.bumper);
    expect(game.phase, GamePhase.playing);
    expect(game.lives, 3);
  });
}
