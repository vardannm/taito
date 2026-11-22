import 'package:flutter_test/flutter_test.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/infinite_progress.dart';
import 'game_test.dart' show advance;

void main() {
  test('repeated analog lifts at the top do not accelerate the camera', () {
    final game = BalanceGame()..start(gameMode: GameMode.infinite);
    game.setControlMode(ControlMode.analog);
    game.survival.shield = 10;
    for (var i = 0; i < 10; i++) {
      game.grabPivot(0);
      game.grabPivot(1);
      game.dragPivot(0, -200);
      game.dragPivot(1, -200);
      final camera = game.cameraOffset;
      final travel = game.ascentSpeed / 120;
      game.step(1 / 120);
      expect(game.cameraOffset - camera, closeTo(travel, 1e-8));
      // The current lift range is 21.25% of the 560-unit board: 440 - 119.
      expect(game.screenY(game.left), closeTo(321, 1e-8));
      expect(game.screenY(game.right), closeTo(321, 1e-8));
      game.releasePivot(0);
      game.releasePivot(1);
    }
  });

  test(
    'holes approach continuously while platform stays at its screen height',
    () {
      final game = BalanceGame()..start(gameMode: GameMode.infinite);
      final hole = game.board.first;
      final before = game.screenY(hole.y);
      game.grabPivot(0);
      game.grabPivot(1);
      advance(game, 2);
      expect(game.screenY(hole.y) - before, greaterThan(68));
      expect(game.screenY(game.left), closeTo(440, .001));
      expect(game.screenY(game.right), closeTo(440, .001));
      expect(game.screenY(game.pivotTargets[0]!), closeTo(440, .001));
      expect(game.score, greaterThan(5));
      game.dragPivot(0, -20);
      advance(game, .1);
      expect(game.screenY(game.left), closeTo(420, .001));
      expect(game.screenY(game.right), closeTo(440, .001));
    },
  );

  test('an approaching hole catches a ball even without any steering', () {
    final game = BalanceGame()..start(gameMode: GameMode.infinite);
    game.lives = 1; // Exercise final-life capture.
    const hole = Hole(180, 390);
    game.board
      ..clear()
      ..add(hole);
    game.left = game.right = hole.y + 30;
    game.ballX = hole.x;
    advance(game, 1.5);
    expect(game.finished, isTrue);
    expect(game.captureX, hole.x);
    expect(game.captureY, hole.y);
  });

  test('pause freezes automatic travel, score and red danger', () {
    final game = BalanceGame()..start(gameMode: GameMode.infinite);
    advance(game, 1);
    game.setPaused(true);
    final camera = game.cameraOffset, left = game.left, red = game.dangerY;
    final score = game.score;
    advance(game, 10);
    expect(game.cameraOffset, camera);
    expect(game.left, left);
    expect(game.dangerY, red);
    expect(game.score, score);
  });

  test('ascent accelerates gradually and has a fixed speed cap', () {
    final game = BalanceGame()..start(gameMode: GameMode.infinite);
    expect(game.ascentSpeed, 89);
    game.maxHeight = 4500;
    expect(
      game.ascentSpeed,
      closeTo(
        89 +
            8.39794921875 * InfiniteDifficulty.speedGrowth +
            6.75 * InfiniteDifficulty.paceGrowth,
        .001,
      ),
    );
    game.maxHeight = 100000;
    expect(
      game.ascentSpeed,
      (89 +
              91 * InfiniteDifficulty.speedGrowth +
              36 * InfiniteDifficulty.paceGrowth) *
          .85,
    );
  });
}
