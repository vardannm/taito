import 'dart:ui' as ui;

import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/menu_mode_backdrops.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the backdrop clock keeps counting when the drift wraps', () {
    final clock = MenuBackdropClock();
    var last = -1.0;
    // Three full drift loops, sampled unevenly, never step backwards.
    for (var i = 0; i <= 90; i++) {
      final drift = (i * .037) % 1;
      final seconds = clock.seconds(drift);
      expect(seconds, greaterThanOrEqualTo(last));
      last = seconds;
    }
    expect(last, greaterThan(MenuBackdropClock.period * 3));
  });

  test(
    'every mode paints its scene on phones, short screens and landscape',
    () {
      final scene = MenuBackdropScene();
      addTearDown(scene.dispose);
      final layouts = <(Size, Rect?)>[
        (const Size(390, 844), const Rect.fromLTRB(0, 144, 390, 488)),
        (const Size(320, 480), const Rect.fromLTRB(0, 112, 320, 170)),
        (const Size(844, 390), const Rect.fromLTRB(0, 60, 404, 356)),
        (const Size(800, 1200), null),
        // A stage that collapsed to nothing still paints the whole screen.
        (const Size(390, 844), const Rect.fromLTRB(0, 500, 390, 500)),
      ];
      for (final mode in [
        GameMode.infinite,
        GameMode.classic,
        GameMode.merge2048,
      ]) {
        for (final (size, stage) in layouts) {
          for (final reducedMotion in [false, true]) {
            // Sample a minute of every scene, past each boss and visitor.
            for (var drift = 0.0; drift < 3; drift += .013) {
              final recorder = ui.PictureRecorder();
              ModeMenuBackdrop(
                mode: mode,
                drift: AlwaysStoppedAnimation(drift % 1),
                scene: scene,
                reducedMotion: reducedMotion,
                stage: stage,
              ).paint(Canvas(recorder), size);
              recorder.endRecording().dispose();
            }
          }
        }
      }
    },
  );

  test('a backdrop repaints for a new mode or stage, not for the same one', () {
    final scene = MenuBackdropScene();
    addTearDown(scene.dispose);
    const drift = AlwaysStoppedAnimation(.2);
    ModeMenuBackdrop painter(GameMode mode, [Rect? stage]) => ModeMenuBackdrop(
      mode: mode,
      drift: drift,
      scene: scene,
      reducedMotion: false,
      stage: stage,
    );
    final infinite = painter(GameMode.infinite);
    expect(painter(GameMode.infinite).shouldRepaint(infinite), isFalse);
    expect(painter(GameMode.classic).shouldRepaint(infinite), isTrue);
    expect(
      painter(
        GameMode.infinite,
        const Rect.fromLTRB(0, 10, 100, 100),
      ).shouldRepaint(infinite),
      isTrue,
    );
  });
}
