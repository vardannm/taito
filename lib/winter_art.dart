import 'dart:math' as math;
import 'package:flutter/material.dart';

const winterGold = Color(0xFFEBC981);
const winterIce = Color(0xFFD9F5F2);
const winterPine = Color(0xFF153E39);

void _star(Canvas canvas, Offset center, double radius, Color color) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final angle = -math.pi / 2 + i * math.pi / 5;
    final p =
        center +
        Offset(math.cos(angle), math.sin(angle)) *
            radius *
            (i.isEven ? 1 : .43);
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  canvas.drawPath(path..close(), Paint()..color = color);
}

void paintWinterTree(
  Canvas canvas,
  Offset base,
  double height, {
  double opacity = 1,
}) {
  final r = height / 2;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: base - Offset(0, height * .04),
        width: height * .1,
        height: height * .2,
      ),
      Radius.circular(height * .02),
    ),
    Paint()..color = const Color(0xFF997444).withValues(alpha: opacity),
  );
  for (var tier = 0; tier < 3; tier++) {
    final y = base.dy - height * (.2 + tier * .22);
    final width = r * (1 - tier * .22);
    final p = Path()
      ..moveTo(base.dx, y - height * .38)
      ..lineTo(base.dx + width, y + height * .12)
      ..quadraticBezierTo(
        base.dx,
        y + height * .04,
        base.dx - width,
        y + height * .12,
      )
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..shader =
            LinearGradient(
              colors: [
                const Color(0xFF79BEA7).withValues(alpha: opacity),
                const Color(0xFF174F46).withValues(alpha: opacity),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(
              Rect.fromLTWH(
                base.dx - width,
                y - height * .38,
                width * 2,
                height * .5,
              ),
            ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(base.dx - width, y + height * .12)
        ..quadraticBezierTo(
          base.dx,
          y + height * .04,
          base.dx + width,
          y + height * .12,
        ),
      Paint()
        ..color = winterIce.withValues(alpha: .65 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = height * .018
        ..strokeCap = StrokeCap.round,
    );
  }
  for (var i = 0; i < 8; i++) {
    final y = base.dy - height * (.22 + (i % 4) * .17);
    final x = base.dx + (i.isEven ? -1 : 1) * height * (.2 - (i % 4) * .04);
    canvas.drawCircle(
      Offset(x, y),
      height * .022,
      Paint()
        ..color = (i.isEven ? winterGold : const Color(0xFFDF7570)).withValues(
          alpha: opacity,
        ),
    );
  }
  _star(
    canvas,
    base - Offset(0, height * 1.02),
    height * .085,
    winterGold.withValues(alpha: opacity),
  );
}

void paintSnowGlobe(
  Canvas canvas,
  Offset center,
  double radius, {
  double time = 0,
  double rotation = 0,
  bool reducedMotion = false,
}) {
  final bounds = Rect.fromCircle(center: center, radius: radius);
  canvas.drawCircle(
    center + Offset(0, radius * .08),
    radius * 1.03,
    Paint()..color = const Color(0xFF071D2A).withAlpha(95),
  );
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..shader = const RadialGradient(
        center: Alignment(-.35, -.45),
        radius: 1.1,
        colors: [Color(0xFFE5FAF9), Color(0xFF78BFCB), Color(0xFF183D50)],
      ).createShader(bounds),
  );
  canvas.save();
  canvas.clipPath(Path()..addOval(bounds.deflate(radius * .035)));
  canvas.drawOval(
    Rect.fromCenter(
      center: center + Offset(0, radius * .74),
      width: radius * 2.1,
      height: radius * .72,
    ),
    Paint()..color = const Color(0xFFE7F3E8),
  );
  paintWinterTree(canvas, center + Offset(0, radius * .66), radius * 1.1);
  final snow = Path();
  for (var i = 0; i < 17; i++) {
    final x = math.sin(i * 14.37) * radius * .87;
    final phase = reducedMotion ? (i * .137) % 1 : (time * .13 + i * .137) % 1;
    final y = center.dy - radius + phase * radius * 2;
    snow.addOval(
      Rect.fromCircle(
        center: Offset(center.dx + x, y),
        radius: radius * (.014 + (i % 3) * .008),
      ),
    );
  }
  canvas.drawPath(snow, Paint()..color = Colors.white.withAlpha(220));
  // The glass shell rolls with the ball while the miniature stays upright.
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(rotation);
  canvas.translate(-center.dx, -center.dy);
  canvas.drawPath(
    Path()..addOval(
      Rect.fromCenter(
        center: center + Offset(-radius * .38, -radius * .42),
        width: radius * .45,
        height: radius * .9,
      ),
    ),
    Paint()..color = Colors.white.withAlpha(90),
  );
  canvas.restore();
  canvas.restore();
  canvas.drawCircle(
    center,
    radius * .98,
    Paint()
      ..color = const Color(0xFFCAEBE7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * .035,
  );
  canvas.drawArc(
    bounds.deflate(radius * .09),
    math.pi * 1.05,
    math.pi * .55,
    false,
    Paint()
      ..color = Colors.white.withAlpha(225)
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * .045
      ..strokeCap = StrokeCap.round,
  );
}

void paintCandyCaneRail(
  Canvas canvas,
  Offset a,
  Offset b, {
  double thickness = 6,
}) {
  final span = (b - a).distance;
  canvas.save();
  canvas.translate(a.dx, a.dy);
  canvas.rotate(math.atan2(b.dy - a.dy, b.dx - a.dx));
  final rect = Rect.fromLTWH(
    -thickness / 2,
    -thickness / 2,
    span + thickness,
    thickness,
  );
  final shape = RRect.fromRectAndRadius(rect, Radius.circular(thickness / 2));
  canvas.drawRRect(shape, Paint()..color = const Color(0xFFF4E8CF));
  canvas.save();
  canvas.clipRRect(shape);
  for (var x = -thickness * 2; x < span + thickness * 2; x += thickness * 2.4) {
    canvas.drawPath(
      Path()
        ..moveTo(x, -thickness)
        ..lineTo(x + thickness * .9, -thickness)
        ..lineTo(x - thickness * .9, thickness)
        ..lineTo(x - thickness * 1.8, thickness)
        ..close(),
      Paint()..color = const Color(0xFFBB4350),
    );
  }
  canvas.drawRect(
    Rect.fromLTWH(0, -thickness / 2, span, thickness * .18),
    Paint()..color = Colors.white.withAlpha(175),
  );
  canvas.restore();
  for (final x in [0.0, span]) {
    canvas.drawCircle(
      Offset(x, 0),
      thickness * .58,
      Paint()..color = winterGold,
    );
    canvas.drawCircle(
      Offset(x, 0),
      thickness * .28,
      Paint()..color = const Color(0xFFFFF5D6),
    );
  }
  canvas.restore();
}

class WinterMenuPainter extends CustomPainter {
  WinterMenuPainter({
    required this.animation,
    required this.stage,
    required this.reducedMotion,
  }) : super(repaint: animation);
  final Animation<double> animation;
  final Rect stage;
  final bool reducedMotion;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = reducedMotion ? .35 : animation.value;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.8, -.9),
          radius: 1.2,
          colors: [
            const Color(0xFF8FCFC8).withAlpha(35),
            const Color(0xFF8FCFC8).withAlpha(0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, size.width, stage.bottom));
    for (var layer = 0; layer < 3; layer++) {
      final flakes = Path();
      for (var i = 0; i < 18; i++) {
        final seed = i * 3 + layer;
        final x =
            ((seed * .6180339887) % 1) * size.width +
            math.sin(t * math.pi * 2 + seed) * 8;
        final y =
            ((seed * .373 + t * (1 + seed % 3)) % 1) * (stage.bottom + 24) - 12;
        flakes.addOval(
          Rect.fromCircle(
            center: Offset(x, y),
            radius: (.65 + layer * .65) * (size.width / 390).clamp(.8, 1.6),
          ),
        );
      }
      canvas.drawPath(
        flakes,
        Paint()..color = winterIce.withAlpha(55 + layer * 38),
      );
    }
    canvas.restore();
    // Evergreen corners leave the wallet, wordmark and buttons readable.
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(side < 0 ? 0 : size.width, 92);
      canvas.scale(side < 0 ? 1 : -1, 1);
      canvas.drawPath(
        Path()
          ..moveTo(-4, -16)
          ..quadraticBezierTo(34, 4, 78, -6),
        Paint()
          ..color = const Color(0xFF377569).withAlpha(220)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final needles = Path();
      for (var i = 0; i < 17; i++) {
        final x = i * 4.5, y = -8 + math.sin(i * .2) * 6;
        needles
          ..moveTo(x, y)
          ..lineTo(x - 4, y - 9 - (i % 3) * 2)
          ..moveTo(x, y)
          ..lineTo(x + 3, y + 8 + (i % 2) * 3);
      }
      canvas.drawPath(
        needles,
        Paint()
          ..color = const Color(0xFF5B9C88).withAlpha(190)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round,
      );
      for (var i = 0; i < 4; i++) {
        final p = Offset(10 + i * 18.0, -7 + math.sin(i) * 4);
        canvas.drawCircle(
          p,
          2.1,
          Paint()
            ..color = (i.isEven ? winterGold : const Color(0xFFE69C8A))
                .withAlpha(
                  reducedMotion
                      ? 180
                      : (175 + 45 * math.sin(t * math.pi * 2 + i)).round(),
                ),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(WinterMenuPainter old) =>
      old.stage != stage ||
      old.reducedMotion != reducedMotion ||
      old.animation != animation;
}

class WinterHeroPainter extends CustomPainter {
  WinterHeroPainter({required this.animation, this.reducedMotion = false})
    : super(repaint: animation);
  final Animation<double> animation;
  final bool reducedMotion;
  @override
  void paint(Canvas canvas, Size size) {
    final t = reducedMotion ? 0.0 : animation.value * 12;
    final middle = Offset(size.width * .5, size.height * .47);
    canvas.drawOval(
      Rect.fromCenter(
        center: middle + Offset(0, size.height * .33),
        width: size.width * .82,
        height: 28,
      ),
      Paint()
        ..shader = RadialGradient(
          colors: [winterIce.withAlpha(45), winterIce.withAlpha(0)],
        ).createShader(Offset.zero & size),
    );
    paintWinterTree(
      canvas,
      Offset(size.width * .17, size.height * .79),
      size.height * .39,
      opacity: .6,
    );
    paintWinterTree(
      canvas,
      Offset(size.width * .84, size.height * .76),
      size.height * .31,
      opacity: .45,
    );
    paintSnowGlobe(
      canvas,
      middle,
      size.height * .35,
      time: t,
      reducedMotion: reducedMotion,
    );
    paintCandyCaneRail(
      canvas,
      Offset(size.width * .2, size.height * .9),
      Offset(size.width * .8, size.height * .84),
      thickness: 10,
    );
    _star(canvas, Offset(size.width * .76, size.height * .19), 7, winterGold);
    _star(
      canvas,
      Offset(size.width * .24, size.height * .3),
      4,
      winterIce.withAlpha(180),
    );
  }

  @override
  bool shouldRepaint(WinterHeroPainter old) =>
      old.reducedMotion != reducedMotion || old.animation != animation;
}

void paintWinterChallengeBackdrop(Canvas canvas) {
  final pine = Path()
    ..moveTo(180, 42)
    ..lineTo(228, 160)
    ..lineTo(209, 158)
    ..lineTo(267, 267)
    ..lineTo(241, 264)
    ..lineTo(306, 440)
    ..quadraticBezierTo(180, 415, 54, 440)
    ..lineTo(119, 264)
    ..lineTo(93, 267)
    ..lineTo(151, 158)
    ..lineTo(132, 160)
    ..close();
  canvas.drawPath(pine, Paint()..color = const Color(0xFF5AAA8C).withAlpha(21));
  canvas.drawPath(
    pine,
    Paint()
      ..color = winterIce.withAlpha(35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
  _star(canvas, const Offset(180, 43), 9, winterGold.withAlpha(190));
}
