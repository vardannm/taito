import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;
import 'package:flutter/material.dart';
import 'game.dart';
import 'ball_world.dart';
import 'ball_cosmetics.dart';
import 'infinite_progress.dart';
import 'maze_gates.dart';
import 'pickup_painter.dart';

const _comboColors = [
  Color(0xFFF2ECDD),
  Color(0xFFA9DAC2),
  Color(0xFF95D2E8),
  Color(0xFFC5B0E6),
  Color(0xFFFFBD98),
  // x6 turns the board dark violet, x7 goes darker still.
  Color(0xFF412A77),
  Color(0xFF16121E),
  Color(0xFF18264D), // x8: deep indigo
  Color(0xFF083B4B), // x9: electric cyan over midnight
  Color(0xFF49331B), // x10: warm gold maximum
];

/// How far the board has gone dark: nothing through x5, full from x6 on.
double comboDarkness(double power) =>
    ((power.clamp(0.0, 1.0) * 9) - 4).clamp(0.0, 1.0);

Color comboEnergyColor(double power) => Color.lerp(
  power < 8 / 9 ? const Color(0xFFCBA8FF) : const Color(0xFF6FEAFF),
  power < 8 / 9 ? const Color(0xFF6FEAFF) : const Color(0xFFFFD778),
  power < 8 / 9
      ? ((power - 5 / 9) * 3).clamp(0.0, 1.0)
      : ((power - 8 / 9) * 9).clamp(0.0, 1.0),
)!;

Color comboColor(double power, {bool background = false}) {
  final steps = _comboColors.length - 1;
  final position = power.clamp(0.0, 1.0) * steps;
  final index = position.floor().clamp(0, steps - 1);
  final color = Color.lerp(
    _comboColors[index],
    _comboColors[index + 1],
    position - index,
  )!;
  // The pale wash keeps early tiers soft; it must not lift the dark tiers.
  return background
      ? Color.lerp(
          color,
          const Color(0xFFF7F3E8),
          .3 * (1 - comboDarkness(power)),
        )!
      : color;
}

/// Combo energy recolors the equipped world without replacing its identity.
List<Color> boardFieldColors(BalanceGame game) {
  final world = BallWorld.of(game.renderCosmetic);
  if (!game.infinite) return world.field;
  final power = (game.survival.visualCombo * InfiniteTuning.visualIntensity)
      .clamp(0.0, 1.0);
  var tint = comboColor(power);
  if (game.renderCosmetic != BallCosmetic.steel) {
    tint = Color.lerp(
      tint,
      Color.lerp(world.field[1], world.accent, .35),
      .65,
    )!;
    tint = Color.lerp(
      tint,
      world.deep ?? Color.lerp(world.top, const Color(0xFF090D1D), .75),
      comboDarkness(power) * .8,
    )!;
  }
  final energized = [
    Color.lerp(tint, Colors.white, .3)!,
    tint,
    Color.lerp(tint, const Color(0xFF77BBB5), .2)!,
  ];
  return [
    for (var i = 0; i < 3; i++)
      Color.lerp(world.field[i], energized[i], (power * 4).clamp(0.0, 1.0))!,
  ];
}

/// Match the playfield gradient so foreground colors follow the visible fade,
/// including transitions back to x1 after a hit, rather than the target combo.
Color infiniteFieldColor(BalanceGame game, Offset point) {
  final area = Rect.fromLTRB(0, game.visibleTop, 360, game.visibleBottom);
  final delta = point - area.topLeft;
  final t =
      ((delta.dx * area.width + delta.dy * area.height) /
              (area.width * area.width + area.height * area.height))
          .clamp(0.0, 1.0);
  Color sample(List<Color> colors) => t <= .5
      ? Color.lerp(colors[0], colors[1], t * 2)!
      : Color.lerp(colors[1], colors[2], (t - .5) * 2)!;
  return sample(boardFieldColors(game));
}

/// Choose the higher-contrast opposite tone; never fade through muddy grey.
Color contrastInk(Color background) =>
    background.computeLuminance() > .179 ? Colors.black : Colors.white;

Color infiniteBoardInk(BalanceGame game, Offset point) =>
    game.arenaStretch > 1.0001
    ? Colors.white
    : contrastInk(infiniteFieldColor(game, point));

/// Paints behind the entire game, including HUD, controls and screen margins.
class InfiniteBackdropPainter extends CustomPainter {
  InfiniteBackdropPainter(
    this.game, {
    required this.reducedMotion,
    Listenable? repaint,
  }) : world = BallWorld.of(game.renderCosmetic),
       super(repaint: repaint);
  final BalanceGame game;
  final BallWorld world;
  final bool reducedMotion;
  @override
  void paint(Canvas c, Size size) {
    final power = game.survival.visualCombo;
    // Keep the control area light enough for every controller's dark labels.
    final color = Color.lerp(
      world.surround,
      boardFieldColors(game)[1],
      power * .12,
    )!;
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, world.surround, .35)!],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(InfiniteBackdropPainter old) =>
      old.game != game ||
      old.world != world ||
      old.reducedMotion != reducedMotion;
}

void paintInfiniteAtmosphere(
  Canvas c,
  BalanceGame game,
  bool reducedMotion, {
  bool subdued = false,
  double horizontalSpread = 1,
}) {
  if (!game.infinite) return;
  final power = (game.survival.visualCombo * InfiniteTuning.visualIntensity)
      .clamp(0.0, 1.0);
  if (power < .005) return;
  // BoardPainter already paints the combo-colored field. Avoid a second
  // full-screen gradient pass on every frame.
  if (reducedMotion) return;
  final fade = subdued ? .35 : 1.0;
  paintComboMotif(c, game, power, game.clock, fade, horizontalSpread);
}

/// The calm combo effect each ball brings from its own world.
enum ComboMotif {
  motes,
  bubbles,
  rain,
  embers,
  snow,
  twinkle,
  petals,
  orbit,
  pulses,
  drift,
}

ComboMotif comboMotif(BallCosmetic ball) => switch (ball) {
  BallCosmetic.coral || BallCosmetic.pearl => ComboMotif.bubbles,
  BallCosmetic.neon => ComboMotif.rain,
  BallCosmetic.nova || BallCosmetic.phoenix => ComboMotif.embers,
  BallCosmetic.aurora ||
  BallCosmetic.comet ||
  BallCosmetic.snowGlobe => ComboMotif.snow,
  BallCosmetic.nebula ||
  BallCosmetic.quasar ||
  BallCosmetic.singularity ||
  BallCosmetic.plasma => ComboMotif.twinkle,
  BallCosmetic.malachite || BallCosmetic.obsidian => ComboMotif.petals,
  BallCosmetic.chronosphere => ComboMotif.orbit,
  BallCosmetic.circuit || BallCosmetic.reactor => ComboMotif.pulses,
  BallCosmetic.eclipse => ComboMotif.drift,
  _ => ComboMotif.motes,
};

/// A few slow, dim particles in the ball's own style. Every shape lands in
/// one of two batched paths, so the cost stays at two draws per frame.
void paintComboMotif(
  Canvas c,
  BalanceGame game,
  double power,
  double t,
  double fade,
  double horizontalSpread,
) {
  final motif = comboMotif(game.renderCosmetic);
  var tint = Color.lerp(
    BallWorld.of(game.renderCosmetic).accent,
    comboEnergyColor(power),
    .25,
  )!;
  if (boardFieldColors(game)[1].computeLuminance() > .3) {
    tint = Color.lerp(tint, const Color(0xFF243052), .45)!;
  }
  // The dark tiers add a few more of the same shapes, never a second effect.
  final genesis = game.renderCosmetic == BallCosmetic.genesis;
  final count = genesis
      ? 3 + (3 * power).round()
      : 4 + (8 * power + 6 * comboDarkness(power)).round();
  final alpha = (.3 + .25 * power) * fade * (genesis ? .45 : 1);
  if (motif == ComboMotif.rain) {
    paintRain(c, count, t, tint.withValues(alpha: alpha), horizontalSpread);
    return;
  }
  final shapes = Path(), halos = Path();
  var stroke = false;
  double column(int i) => ((i * 97) % 300 + 20.0) * horizontalSpread;
  Offset rising(int i, double speed, double sway) => Offset(
    column(i) + math.sin(t * .6 + i) * sway,
    560 - (t * speed * (1 + i % 3 * .3) + i * 137) % 600,
  );
  Offset falling(int i, double speed, double sway) => Offset(
    column(i) + math.sin(t * .5 + i * 1.3) * sway,
    (t * speed * (1 + i % 3 * .25) + i * 137) % 600 - 30,
  );
  void dot(Offset p, double r, double halo) {
    shapes.addOval(Rect.fromCircle(center: p, radius: r));
    if (halo > 0) halos.addOval(Rect.fromCircle(center: p, radius: halo));
  }

  for (var i = 0; i < count; i++) {
    switch (motif) {
      case ComboMotif.motes:
        dot(rising(i, 9, 8), 1.6, 5);
      case ComboMotif.embers:
        dot(rising(i, 16, 6), 1.4, 4);
      case ComboMotif.bubbles:
        stroke = true;
        final p = rising(i, 14, 6), r = 2.5 + i % 3 * 1.5;
        shapes.addOval(Rect.fromCircle(center: p, radius: r));
        halos.addOval(
          Rect.fromCircle(center: p - Offset(r, r) * .4, radius: .8),
        );
      case ComboMotif.snow:
        dot(falling(i, 10, 10), 1.5, 4);
      case ComboMotif.rain:
        // Handled by paintRain above.
        break;
      case ComboMotif.twinkle:
        final p = Offset(column(i), ((i * i * 53 + i * 29) % 470) + 35.0);
        final glow = (math.sin(t * .9 + i * 2.1) + 1) / 2;
        if (glow < .3) continue;
        final r = 2 + 3 * glow, w = r * .25;
        shapes.addPolygon([
          p + Offset(0, -r),
          p + Offset(w, -w),
          p + Offset(r, 0),
          p + Offset(w, w),
          p + Offset(0, r),
          p + Offset(-w, w),
          p + Offset(-r, 0),
          p + Offset(-w, -w),
        ], true);
        halos.addOval(Rect.fromCircle(center: p, radius: 4 * glow));
      case ComboMotif.petals:
        final p = falling(i, 12, 14);
        final a = t * .8 + i;
        final d = Offset(math.cos(a), math.sin(a)) * 5;
        final n = Offset(-d.dy, d.dx) * .45;
        shapes.addPolygon([p - d, p + n, p + d, p - n], true);
      case ComboMotif.orbit:
        // Sparks tick around the clock face, easing into each second.
        final step = t.floor() + Curves.easeOut.transform(t % 1);
        final a = (step + i * 60 / count) * math.pi / 30 - math.pi / 2;
        final o = Offset(170 * horizontalSpread, 132);
        dot(o + Offset(math.cos(a), math.sin(a)) * 104, 1.8, 5);
      case ComboMotif.pulses:
        final y = (i * 61 % 460) + 40.0;
        final x =
            ((t * 30 * (1 + i % 3 * .2) + i * 137) % 400 - 30) *
            horizontalSpread;
        shapes.addRect(Rect.fromLTWH(x, y - .6, 10, 1.2));
        halos.addRect(Rect.fromLTWH(x - 4, y - 1.5, 18, 3));
      case ComboMotif.drift:
        dot(
          Offset(
            ((t * 12 * (1 + i % 3 * .3) + i * 137) % 380 - 20) *
                horizontalSpread,
            (i * 173 % 440) + 60 + math.sin(t * .5 + i) * 6,
          ),
          1.2,
          3.5,
        );
    }
  }
  c.drawPath(halos, Paint()..color = tint.withValues(alpha: alpha * .35));
  c.drawPath(
    shapes,
    Paint()
      ..color = tint.withValues(alpha: alpha)
      ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = .9,
  );
}

/// Reused across frames so Neon's rain allocates nothing while it falls.
final _rainBuffer = Float32List(maxRainDrops * 4);
const maxRainDrops = 10;

/// Neon's rain is the one motif that moves fast, so it is also the leanest:
/// at most [maxRainDrops] streaks, written into a pooled buffer and drawn as
/// plain line segments in one call. No path is built or stroked per frame.
void paintRain(
  Canvas c,
  int count,
  double t,
  Color tint,
  double horizontalSpread,
) {
  final drops = math.min(maxRainDrops, (count * .6).ceil());
  for (var i = 0; i < drops; i++) {
    final x = ((i * 97) % 300 + 20.0) * horizontalSpread;
    final y = (t * 60 * (1 + i % 3 * .15) + i * 151) % 620 - 40;
    _rainBuffer
      ..[i * 4] = x
      ..[i * 4 + 1] = y
      ..[i * 4 + 2] = x - 2
      ..[i * 4 + 3] = y + 10;
  }
  c.drawRawPoints(
    PointMode.lines,
    Float32List.sublistView(_rainBuffer, 0, drops * 4),
    Paint()
      ..color = tint
      ..strokeWidth = .9,
  );
}

void paintInfiniteItems(Canvas c, BalanceGame game, bool reducedMotion) {
  if (!game.infinite) return;
  for (final item in game.survival.items) {
    final p = Offset(item.x, game.screenY(item.y));
    if (p.dy < game.visibleTop - 14 || p.dy > game.visibleBottom + 14) {
      continue;
    }
    // Each pickup bobs on its own phase, so a row of them never pulses as one.
    final phase = item.x * .07;
    final bob = reducedMotion ? 0.0 : math.sin(game.clock * 2.2 + phase) * 1.4;
    paintPickup(c, Offset(p.dx, p.dy + bob), switch (item.kind) {
      InfiniteItemKind.combo => PickupFace.combo,
      InfiniteItemKind.shield => PickupFace.shield,
      InfiniteItemKind.heart => PickupFace.heart,
      InfiniteItemKind.magnet => PickupFace.magnet,
    }, reducedMotion ? 0 : (game.clock * .55 + phase) % 1);
  }
}

/// Bounded, blur-free energy: gradients and shared paths avoid a separate
/// blur render pass for every spark/arc. Cost does not grow with pace/combo.
void paintInfiniteEnergy(
  Canvas c,
  BalanceGame game,
  bool reducedMotion, {
  double horizontalStretch = 1,
}) {
  if (!game.infinite || game.survival.visualCombo < .15) return;
  final power = game.survival.visualCombo.clamp(0.0, 1.0);
  final strength = ((power - .15) / .85).clamp(0.0, 1.0);
  final a = Offset(20 * horizontalStretch, game.screenY(game.left));
  final b = Offset(340 * horizontalStretch, game.screenY(game.right));
  if (math.max(a.dy, b.dy) < -40 || math.min(a.dy, b.dy) > 610) return;
  final direction = b - a, span = direction.distance;
  if (span <= 0) return;
  final time = game.clock;
  final gold = comboEnergyColor(power),
      amber = Color.lerp(gold, const Color(0xFFFF8A32), .3)!;
  final pulse =
      (reducedMotion ? 1.0 : .85 + math.sin(time * 5) * .1) * strength;
  c.save();
  c.translate(a.dx, a.dy);
  c.rotate(math.atan2(direction.dy, direction.dx));

  // A single soft gradient supplies the aura without a Gaussian blur.
  final aura = Rect.fromLTWH(-8, -26, span + 16, 46);
  c.drawRect(
    aura,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          gold.withAlpha(0),
          gold.withValues(alpha: .23 * pulse),
          amber.withValues(alpha: .12 * pulse),
          amber.withAlpha(0),
        ],
        stops: const [0, .55, .72, 1],
      ).createShader(aura),
  );
  if (!reducedMotion) {
    final arcs = Path();
    for (var arc = 0; arc < (1 + 4 * strength).ceil(); arc++) {
      arcs.moveTo(0, 0);
      for (var i = 1; i < 12; i++) {
        final t = i / 12;
        final wave = math.sin(
          t * math.pi * (3 + arc % 3) + time * 5.5 + arc * 2.1,
        );
        arcs.lineTo(
          t * span,
          -3 - arc * 1.5 - math.sin(t * math.pi) * wave * (2 + 5 * strength),
        );
      }
      arcs.lineTo(span, 0);
    }
    c.drawPath(
      arcs,
      Paint()
        ..color = amber.withValues(alpha: .18 * strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round,
    );
    c.drawPath(
      arcs,
      Paint()
        ..color = gold.withValues(alpha: .75 * strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    final sparkPaint = Paint();
    final sparks = Path();
    for (var i = 0; i < (4 + 12 * strength).ceil(); i++) {
      final life = (time * .65 + i * .117) % 1;
      final x =
          (i * 71 % (span - 10)) + 5 + math.sin(i * 2.71 + time * 4) * 3 * life;
      sparks.addOval(
        Rect.fromCircle(
          center: Offset(x, -5 - life * (10 + 18 * strength)),
          radius: 1.8 * (1 - life) * strength,
        ),
      );
    }
    c.drawPath(
      sparks,
      sparkPaint..color = gold.withValues(alpha: .65 * strength),
    );
    final surgePaint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xEEFFF9DD), Color(0x77FFC247), Color(0x00FFC247)],
      ).createShader(const Rect.fromLTWH(-9, -9, 18, 18));
    for (var i = 0; i < 2; i++) {
      c.save();
      c.translate(((time * .65 + i / 2) % 1) * span, 0);
      c.drawCircle(Offset.zero, 9, surgePaint);
      c.restore();
    }
  }
  c.drawLine(
    Offset.zero,
    Offset(span, 0),
    Paint()
      ..color = gold.withValues(alpha: .45 * pulse)
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round,
  );
  c.drawLine(
    Offset.zero,
    Offset(span, 0),
    Paint()
      ..color = gold.withValues(alpha: .85 * strength)
      ..strokeWidth = 1 + 1.5 * strength
      ..strokeCap = StrokeCap.round,
  );
  c.restore();
  if (game.ballScale > 0) {
    final ball = Offset(
      game.visualX * horizontalStretch,
      game.screenY(game.visualY),
    );
    c.drawCircle(
      ball,
      9 + 6 * strength,
      Paint()
        ..color = gold.withValues(alpha: .28 * strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 + 2 * strength,
    );
  }
}

/// The field shows actual collection reach; the inner arc is the pickup timer.
void paintInfiniteMagnet(Canvas c, BalanceGame game, bool reducedMotion) {
  if (!game.infinite || game.magnetRadius <= 0 || game.ballScale <= 0) return;
  final p = Offset(game.visualX, game.screenY(game.visualY));
  const tint = Color(0xFF8655CF);
  final radius = game.magnetRadius;
  c.save();
  c.clipRect(Rect.fromLTRB(20, game.visibleTop, 340, game.visibleBottom + 14));
  c.drawCircle(
    p,
    radius,
    Paint()..color = tint.withValues(alpha: 12 / 255 * 1.15),
  );
  c.drawCircle(
    p,
    radius,
    Paint()
      ..color = tint.withAlpha(80)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2,
  );
  if (!reducedMotion) {
    final wave = 1 - (game.clock * .6) % 1;
    c.drawCircle(
      p,
      radius * wave,
      Paint()
        ..color = tint.withValues(alpha: .12 * (1 - wave))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }
  c.restore();
  if (game.survival.magnet > 0) {
    final remaining = (game.survival.magnet / game.magnetDuration).clamp(
      0.0,
      1.0,
    );
    c.drawArc(
      Rect.fromCircle(center: p, radius: 21),
      -math.pi / 2,
      math.pi * 2 * remaining,
      false,
      Paint()
        ..color = tint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final time = TextPainter(
      text: TextSpan(
        text: '${game.survival.magnet.ceil()}s',
        style: const TextStyle(
          fontFamily: 'sans-serif',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Color(0xFFF8F2FF),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = 30 + time.width;
    final left = (p.dx - width / 2).clamp(22.0, 338 - width);
    final above = p.dy - 49;
    final top = (above < game.visibleTop + 4 ? p.dy + 27 : above).clamp(
      game.visibleTop + 4,
      548.0,
    );
    final bounds = Rect.fromLTWH(left, top, width, 23);
    final badge = RRect.fromRectAndRadius(bounds, const Radius.circular(11.5));
    c.drawRRect(
      badge.shift(const Offset(0, 2)),
      Paint()..color = const Color(0x30000000),
    );
    c.drawRRect(
      badge,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xF21A2730), Color(0xF22D2540)],
        ).createShader(bounds),
    );
    c.drawRRect(
      badge,
      Paint()
        ..color = const Color(0xFFB49AD7).withAlpha(125)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7,
    );
    // A tiny horseshoe magnet, with the pickup's blue and red pole tips.
    final icon = Offset(left + 11, top + 10.5);
    c.drawPath(
      Path()
        ..moveTo(icon.dx - 3.5, icon.dy - 3)
        ..lineTo(icon.dx - 3.5, icon.dy + 1)
        ..cubicTo(
          icon.dx - 3.5,
          icon.dy + 5.5,
          icon.dx + 3.5,
          icon.dy + 5.5,
          icon.dx + 3.5,
          icon.dy + 1,
        )
        ..lineTo(icon.dx + 3.5, icon.dy - 3),
      Paint()
        ..color = const Color(0xFFDDCFF2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    for (final pole in [
      (icon.dx - 3.5, const Color(0xFF7BD6E2)),
      (icon.dx + 3.5, const Color(0xFFF498A8)),
    ]) {
      c.drawLine(
        Offset(pole.$1, icon.dy - 3.5),
        Offset(pole.$1, icon.dy - 1.5),
        Paint()
          ..color = pole.$2
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
    time.paint(c, Offset(left + 22, top + (21 - time.height) / 2));
    final track = Rect.fromLTWH(left + 12, top + 19, width - 24, 1.5);
    c.drawRRect(
      RRect.fromRectAndRadius(track, const Radius.circular(1)),
      Paint()..color = const Color(0xFFB49AD7).withAlpha(45),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          track.left,
          track.top,
          track.width * remaining,
          track.height,
        ),
        const Radius.circular(1),
      ),
      Paint()..color = const Color(0xFFC7A4F4),
    );
    time.dispose();
  }
}

void paintInfiniteShield(Canvas c, BalanceGame game, bool reducedMotion) {
  if (!game.infinite || !game.survival.protected || game.ballScale <= 0) return;
  final p = Offset(game.visualX, game.screenY(game.visualY));
  final shield = game.survival.shield > 0;
  final tint = shield ? const Color(0xFF16899D) : const Color(0xFF618A4C);
  final pulse = reducedMotion
      ? 0.0
      : math.sin(game.clock * (game.survival.shield < 3 ? 10 : 5));
  c.drawCircle(p, 13 + pulse, Paint()..color = tint.withAlpha(35));
  c.drawCircle(
    p,
    13 + pulse,
    Paint()
      ..color = tint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8,
  );
  if (shield)
    c.drawArc(
      Rect.fromCircle(center: p, radius: 16),
      -math.pi / 2,
      math.pi * 2 * game.survival.shield / InfiniteTuning.shieldSeconds,
      false,
      Paint()
        ..color = tint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
}

/// Laser gates during an Infinite maze section: one batched path for every
/// beam, so a screenful of them costs the same handful of draws as one.
void paintMazeGates(Canvas c, BalanceGame game, bool reducedMotion) {
  if (game.mazeGates.isEmpty) return;
  final beams = Path(), posts = Path();
  var brightest = 0.0;
  for (final gate in game.mazeGates) {
    if (gate.y < game.visibleTop - 20 || gate.y > game.visibleBottom + 20) {
      continue;
    }
    final lit = gate.intensity;
    brightest = math.max(brightest, lit);
    beams
      ..moveTo(MazeGate.edge, gate.y)
      ..lineTo(gate.gapLeft, gate.y)
      ..moveTo(gate.gapRight, gate.y)
      ..lineTo(MazeGate.edge + MazeGate.span, gate.y);
    // Bright posts mark the opening, so the safe lane reads at a glance.
    for (final x in [gate.gapLeft, gate.gapRight]) {
      posts.addRect(
        Rect.fromCenter(center: Offset(x, gate.y), width: 3, height: 15),
      );
    }
  }
  if (brightest <= 0) return;
  final pulse = reducedMotion ? 1.0 : .86 + .14 * math.sin(game.clock * 3);
  c.drawPath(
    beams,
    Paint()
      ..color = const Color(
        0xFFFF343E,
      ).withValues(alpha: .26 * pulse * brightest)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round,
  );
  c.drawPath(
    beams,
    Paint()
      ..color = const Color(0xFFFF3D49).withValues(alpha: brightest)
      ..style = PaintingStyle.stroke
      ..strokeWidth = MazeGate.beamHalf * 2
      ..strokeCap = StrokeCap.round,
  );
  c.drawPath(
    beams,
    Paint()
      ..color = const Color(0xFFFFD5CE).withValues(alpha: brightest)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9,
  );
  c.drawPath(
    posts,
    Paint()..color = const Color(0xFFFFE9A8).withValues(alpha: .9 * brightest),
  );
}
