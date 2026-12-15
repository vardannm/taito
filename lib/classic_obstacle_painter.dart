import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'game.dart';
import 'classic_obstacles.dart';

/// Soft cushions and harmless shutters use blue/mint, distinct from lethal red.
void paintClassicObstacles(
  Canvas canvas,
  BalanceGame game,
  bool reducedMotion,
  void Function(Canvas, String, Offset, double, Color) paintLabel,
) {
  const blue = Color(0xFF62C6E7), dark = Color(0xFF163D4A);
  for (final bumper in game.bumpers) {
    final center = Offset(bumper.x, bumper.y);
    final age = game.clock - game.lastBumperAt;
    final hit =
        game.lastBumperX == bumper.x &&
        game.lastBumperY == bumper.y &&
        age < .4;
    final radius = bumper.radius;
    if (hit && !reducedMotion) {
      canvas.drawCircle(
        center,
        radius + 4 + age * 30,
        Paint()
          ..color = blue.withValues(alpha: (1 - age / .4) * .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    canvas.drawCircle(
      center + const Offset(0, 3),
      radius + 2,
      Paint()..color = Colors.black.withValues(alpha: .22),
    );
    canvas.drawCircle(center, radius + 2, Paint()..color = dark);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.35, -.45),
          colors: [const Color(0xFFC8F5FF), blue, const Color(0xFF24748E)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    canvas.drawCircle(
      center,
      radius - 4,
      Paint()
        ..color = dark.withValues(alpha: .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // A spring glyph makes contact behavior readable without a label.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final spring = Path()..moveTo(-7, 1);
    for (var i = 0; i < 4; i++) {
      spring.lineTo(-5 + i * 3.5, i.isEven ? -4 : 4);
    }
    spring.lineTo(7, -1);
    canvas.drawPath(
      spring,
      Paint()
        ..color = dark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }
  for (final gate in game.gates) {
    final open = game.gateOpen(gate);
    final warning = gate.warningAt(game.holeTime);
    final color = warning
        ? const Color(0xFFF0BD65)
        : open
        ? const Color(0xFF85DDC6)
        : blue;
    final direction = gate.vertical ? const Offset(0, 1) : const Offset(1, 0);
    final center = Offset(gate.x, gate.y);
    final start = center - direction * (gate.length / 2);
    final end = center + direction * (gate.length / 2);
    final outline = Paint()
      ..color = dark
      ..strokeWidth = ClassicGate.thickness + 4
      ..strokeCap = StrokeCap.round;
    final rail = Paint()
      ..color = color
      ..strokeWidth = ClassicGate.thickness
      ..strokeCap = StrokeCap.round;
    // The faint guide stays visible while the shutter retracts into its posts.
    for (var d = 0.0; d < gate.length; d += 12) {
      canvas.drawLine(
        start + direction * d,
        start + direction * math.min(d + 5, gate.length),
        Paint()
          ..color = color.withValues(alpha: .3)
          ..strokeWidth = 1.5,
      );
    }
    if (!open) {
      final age = game.clock - game.lastBumperAt;
      final hit =
          game.lastBumperX == gate.x && game.lastBumperY == gate.y && age < .4;
      if (hit && !reducedMotion) {
        canvas.drawLine(
          start,
          end,
          Paint()
            ..color = blue.withValues(alpha: (1 - age / .4) * .5)
            ..strokeWidth = ClassicGate.thickness + 6 + age * 24
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.drawLine(start, end, outline);
      canvas.drawLine(start, end, rail);
      // Repeat the bumper's spring motif along the bar to signal rebound.
      final normal = gate.vertical ? const Offset(1, 0) : const Offset(0, 1);
      final spring = Path()..moveTo(start.dx, start.dy);
      for (var d = 8.0, i = 0; d < gate.length - 6; d += 8, i++) {
        final p = start + direction * d + normal * (i.isEven ? -2 : 2);
        spring.lineTo(p.dx, p.dy);
      }
      spring.lineTo(end.dx, end.dy);
      canvas.drawPath(
        spring,
        Paint()
          ..color = dark.withValues(alpha: .75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      canvas.drawLine(start, start + direction * 10, outline);
      canvas.drawLine(end - direction * 10, end, outline);
      canvas.drawLine(start, start + direction * 10, rail);
      canvas.drawLine(end - direction * 10, end, rail);
    }
    for (final p in [start, end]) {
      canvas.drawCircle(p, 6.5, Paint()..color = dark);
      canvas.drawCircle(p, 3.5, Paint()..color = color);
    }
    final holding = open && !gate.openAt(game.holeTime);
    final seconds = gate.remainingAt(game.holeTime).ceil();
    final label = holding
        ? 'PASS'
        : open
        ? (warning ? 'CLOSING' : 'OPEN ${seconds}s')
        : 'OPENS ${seconds}s';
    final badge =
        center + (gate.vertical ? const Offset(30, 0) : const Offset(0, -14));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: badge, width: 52, height: 14),
        const Radius.circular(5),
      ),
      Paint()..color = dark,
    );
    paintLabel(canvas, label, badge, 9, color);
  }
}
