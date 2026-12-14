import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import 'game.dart' show GameMode;
import 'infinite_boss.dart';
import 'infinite_boss_painter.dart' show bossAccents, paintBossBody;
import 'infinite_progress.dart' show InfiniteTuning;
import 'late_enemies.dart';
import 'late_enemy_painter.dart' show paintLateEnemyBody;
import 'menu_design.dart';
import 'merge.dart' show formatMergeNumber;
import 'merge_widgets.dart' show numberColor;
import 'pickup_painter.dart' show paintBrassCoin, paintLevelStar;

/// The menu's living backgrounds: each mode shows what it is about. Infinite
/// climbs past bosses, visitors and lasers; Classic drifts over holes where a
/// ball sinks into each target and earns a star; Merge floats numbers that
/// glide together and combine.
///
/// Everything is posed from one clock. Nothing simulates, collides or spawns,
/// so a frame costs a few hundred draw calls and never touches a run. The
/// lively actors keep to the open stage around the ball; only faint ambient
/// details reach under the menu's text, where the shade covers them.

/// Turns the menu's repeating drift into one continuous clock, so no scene
/// jumps when the drift wraps.
class MenuBackdropClock {
  static const period = 24.0;
  double _last = 0;
  int _loops = 0;

  double seconds(double drift) {
    if (drift < _last - .5) _loops++;
    _last = drift;
    return (_loops + drift) * period;
  }
}

/// Persistent actors and text for the backdrops, kept across frames so a
/// repaint only poses them.
class MenuBackdropScene {
  final clock = MenuBackdropClock();
  final _bosses = <BossKind, InfiniteBoss>{};
  final _visitors = <int, LateEnemyEncounter>{};
  final _labels = <String, TextPainter>{};

  InfiniteBoss boss(BossKind kind) =>
      _bosses.putIfAbsent(kind, () => InfiniteBoss(kind: kind));

  LateEnemyEncounter visitor(LateEnemyKind kind, int side) =>
      _visitors.putIfAbsent(
        kind.index * 2 + side,
        () => LateEnemyEncounter(
          kind: kind,
          // Game units: a perch on its own side, aiming across at the ball.
          origin: (x: side == 0 ? 60.0 : 300.0, y: 180.0),
          target: (x: 180.0, y: 300.0),
        ),
      );

  /// Laid-out text, cached by its content and style key.
  TextPainter label(String key, String text, TextStyle style) {
    final cached = _labels[key];
    if (cached != null) return cached;
    if (_labels.length > 96) {
      for (final painter in _labels.values) {
        painter.dispose();
      }
      _labels.clear();
    }
    return _labels[key] = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  void dispose() {
    for (final painter in _labels.values) {
      painter.dispose();
    }
    _labels.clear();
  }
}

/// A stable pseudo-random fraction in [0, 1) for [n].
double _hash(int n) {
  final x = math.sin(n * 127.1 + 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

double _ease(double t) => Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));

/// Rises from 0 to 1 over [fadeIn], holds, and falls back over the final
/// [fadeOut] of a slot [length] seconds long.
double _presence(double local, double length, double fadeIn, double fadeOut) =>
    math.min(_ease(local / fadeIn), _ease((length - local) / fadeOut));

class ModeMenuBackdrop extends CustomPainter {
  ModeMenuBackdrop({
    required this.mode,
    required this.drift,
    required this.scene,
    required this.reducedMotion,
    this.stage,
  }) : super(repaint: drift);

  final GameMode mode;
  final Animation<double> drift;
  final MenuBackdropScene scene;
  final bool reducedMotion;

  /// The open area between the menu's header and its footer, where the ball
  /// stands. Defaults to a typical phone layout.
  final Rect? stage;

  /// Reduced motion freezes every scene on a moment that shows it all.
  static const _stillMoment = 3.4;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = reducedMotion ? _stillMoment : scene.clock.seconds(drift.value);
    final area =
        (stage ??
                Rect.fromLTRB(
                  0,
                  size.height * .16,
                  size.width,
                  size.height * .58,
                ))
            .intersect(Offset.zero & size);
    final frame = _Frame(
      canvas,
      size,
      area.isEmpty ? Offset.zero & size : area,
      t,
      scene,
      reducedMotion,
    );
    final night = switch (mode) {
      GameMode.classic => const Color(0xFF1C1810),
      GameMode.merge2048 => const Color(0xFF1A1430),
      _ => const Color(0xFF081420),
    };
    switch (mode) {
      case GameMode.classic:
        _ClassicScene(frame).paint();
      case GameMode.merge2048:
        _MergeScene(frame).paint();
      default:
        _InfiniteScene(frame).paint();
    }
    _shade(canvas, size, frame.stage, night);
  }

  /// Dims the header, then fades into the menu colour behind the footer, so
  /// text stays readable and the ball stays the brightest thing on screen.
  void _shade(Canvas canvas, Size size, Rect stage, Color night) {
    final head = Rect.fromLTRB(0, 0, size.width, stage.top + stage.height * .1);
    canvas.drawRect(
      head,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .75, 1],
          colors: [
            night.withAlpha(215),
            night.withAlpha(150),
            night.withAlpha(0),
          ],
        ).createShader(head),
    );
    final shade = menuSceneryShade;
    // The footer sits below the stage on phones and beside it in landscape.
    final beside = stage.right < size.width - 1;
    final edge = beside ? stage.right : stage.bottom;
    final fade = (beside ? stage.width : stage.height) * .28;
    final Rect band, rest;
    if (beside) {
      band = Rect.fromLTRB(edge - fade, 0, edge, size.height);
      rest = Rect.fromLTRB(edge, 0, size.width, size.height);
    } else {
      band = Rect.fromLTRB(0, edge - fade, size.width, edge);
      rest = Rect.fromLTRB(0, edge, size.width, size.height);
    }
    final along = beside
        ? (Alignment.centerLeft, Alignment.centerRight)
        : (Alignment.topCenter, Alignment.bottomCenter);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: along.$1,
          end: along.$2,
          colors: [shade.withAlpha(0), shade.withAlpha(215)],
        ).createShader(band),
    );
    if (!rest.isEmpty) {
      canvas.drawRect(
        rest,
        Paint()
          ..shader = LinearGradient(
            begin: along.$1,
            end: along.$2,
            colors: [shade.withAlpha(215), shade.withAlpha(250)],
          ).createShader(rest),
      );
    }
  }

  @override
  bool shouldRepaint(ModeMenuBackdrop old) =>
      old.mode != mode ||
      old.drift != drift ||
      old.scene != scene ||
      old.reducedMotion != reducedMotion ||
      old.stage != stage;
}

/// What every scene draws with: the canvas, the clock, and the stage.
class _Frame {
  _Frame(this.c, this.size, this.stage, this.t, this.scene, this.reducedMotion)
    : w = size.width,
      h = size.height,
      // Actors scale with the phone, and shrink on short stages.
      k = math.min(size.width / 375, stage.height / 330).clamp(.6, 1.5);
  final Canvas c;
  final Size size;
  final Rect stage;
  final double t, w, h, k;
  final MenuBackdropScene scene;
  final bool reducedMotion;

  /// A point on the stage, in fractions of its size.
  Offset at(double x, double y) =>
      Offset(stage.left + stage.width * x, stage.top + stage.height * y);

  /// Where the menu ball stands, with room around it kept clear.
  Offset get ball => at(.5, .45);

  void glow(Offset center, double radius, Color color) {
    c.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withAlpha(0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  void sky(List<Color> colors) => c.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(Offset.zero & size),
  );

  /// A glowing shot: a soft halo, a coloured body and a hot white core.
  void shot(Offset p, double radius, Color color, double opacity) {
    if (opacity <= 0) return;
    c.drawCircle(
      p,
      radius * 2.6,
      Paint()..color = color.withValues(alpha: .22 * opacity),
    );
    c.drawCircle(p, radius, Paint()..color = color.withValues(alpha: opacity));
    c.drawCircle(
      p,
      radius * .42,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );
  }
}

/// Infinite: an endless night climb. Stars and height marks stream past,
/// coins tumble by, visitors perch on the sides and spit at the ball, lasers
/// warn and fire, and every boss takes its turn overhead, raining shots.
class _InfiniteScene {
  _InfiniteScene(this.f);
  final _Frame f;

  static const _laserRed = Color(0xFFE34336), _laserCore = Color(0xFFFFF1D6);
  static const _bossOrder = [
    BossKind.skyWarden,
    BossKind.novaPulsar,
    BossKind.tideHerald,
    BossKind.chronoKeeper,
    BossKind.venomCrown,
    BossKind.prismReaver,
    BossKind.stormColossus,
    BossKind.eclipseSeraph,
  ];
  static const _visitorShot = [
    Color(0xFFA6F01E),
    Color(0xFFFFE14D),
    Color(0xFFFF5BD8),
    Color(0xFFFF6A4A),
    Color(0xFF7CFF4F),
  ];
  static const _bossSlot = 8.0;

  Canvas get c => f.c;
  double get t => f.t;
  double get w => f.w;
  double get h => f.h;
  double get k => f.k;

  /// The climb scrolls the world down past the ball, in pixels per second.
  double get climb => 26 * k;

  void paint() {
    f.sky(const [Color(0xFF0E1033), Color(0xFF0B1C2C), Color(0xFF07171E)]);
    f.glow(
      f.at(.22 + .06 * math.sin(t * .13), .15),
      w * .75,
      const Color(0xFF6A3BA8).withAlpha(70),
    );
    f.glow(
      f.at(.82 + .05 * math.cos(t * .1), .7),
      w * .6,
      const Color(0xFF1C8A93).withAlpha(60),
    );
    stars();
    rails();
    coins();
    laser();
    visitors();
    boss();
  }

  void stars() {
    final paint = Paint();
    final span = h + 20;
    for (var i = 0; i < 48; i++) {
      final depth = .25 + .75 * _hash(i + 200);
      final y = (_hash(i + 100) * span + t * climb * (.25 + depth)) % span - 10;
      final x = _hash(i) * w;
      final twinkle = .55 + .45 * math.sin(t * (1 + 2.5 * _hash(i + 300)) + i);
      paint.color = const Color(
        0xFFE8F1FF,
      ).withAlpha((35 + 170 * depth * twinkle).round());
      c.drawCircle(Offset(x, y), (.6 + 1.4 * depth) * k, paint);
    }
  }

  /// The board's side rails with height marks, rising as the climb goes on.
  void rails() {
    final rail = Paint()
      ..color = const Color(0x2EA9CBEF)
      ..strokeWidth = 1.2;
    final tick = Paint()
      ..color = const Color(0x55A9CBEF)
      ..strokeWidth = 1.2;
    final left = 14 * k, right = w - 14 * k;
    c.drawLine(Offset(left, 0), Offset(left, h), rail);
    c.drawLine(Offset(right, 0), Offset(right, h), rail);
    final gap = 72 * k;
    final travelled = t * climb;
    final first = (travelled / gap).floor();
    final offset = travelled % gap;
    for (var n = -1; n * gap < h + gap; n++) {
      final y = n * gap + offset;
      final id = first - n;
      c.drawLine(Offset(left, y), Offset(left + 7 * k, y), tick);
      c.drawLine(Offset(right, y), Offset(right - 7 * k, y), tick);
      if (id.isOdd) continue;
      final metres = (id + 40) * 25;
      final text = f.scene.label(
        'm$metres${k.toStringAsFixed(2)}',
        '$metres m',
        TextStyle(
          color: const Color(0x80A9CBEF),
          fontFamily: 'sans-serif',
          fontSize: 9 * k,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      );
      text.paint(c, Offset(left + 10 * k, y - text.height / 2));
    }
  }

  void coins() {
    final span = h * .8;
    for (var i = 0; i < 4; i++) {
      final y = (_hash(i + 40) * span + t * climb * .9) % span - 20;
      final x = w * (.12 + .76 * _hash(i + 50)) + math.sin(t * .7 + i) * 10;
      final spin = f.reducedMotion ? 1.0 : math.cos(t * (2 + i * .4) + i);
      paintBrassCoin(c, Offset(x, y), 7.5 * k, spin);
    }
  }

  /// One beam every few seconds: a dashed red warning, then the shot. Beams
  /// cross above the ball or run down a side, never through it.
  void laser() {
    const length = 5.2;
    final n = (t / length).floor();
    final local = t - n * length;
    if (local > 2.4) return;
    final vertical = n % 3 == 2;
    final Offset a, b;
    if (vertical) {
      final side = _hash(n * 7 + 2) < .5;
      final x = side
          ? .08 + .12 * _hash(n * 7 + 3)
          : .8 + .12 * _hash(n * 7 + 3);
      a = f.at(x, 0);
      b = f.at(x, 1);
    } else {
      final y = .06 + .16 * _hash(n * 7 + 1);
      a = Offset(0, f.at(0, y).dy);
      b = Offset(w, a.dy);
    }
    final band = vertical
        ? Rect.fromLTRB(a.dx - 10 * k, a.dy, a.dx + 10 * k, b.dy)
        : Rect.fromLTRB(0, a.dy - 10 * k, w, a.dy + 10 * k);
    if (local < 1.3) {
      final pulse = .6 + .4 * math.sin(local * math.pi * 6);
      c.drawRect(band, Paint()..color = _laserRed.withAlpha(28));
      final dash = Paint()
        ..color = _laserRed.withAlpha((230 * pulse).round())
        ..strokeWidth = 2 * k
        ..strokeCap = StrokeCap.round;
      final length = (b - a).distance;
      final direction = (b - a) / length;
      for (var d = 6.0; d < length - 6; d += 16 * k) {
        c.drawLine(a + direction * d, a + direction * (d + 8 * k), dash);
      }
    } else {
      final fire = local < 1.95
          ? 1.0
          : 1 - ((local - 1.95) / .45).clamp(0.0, 1.0);
      final flicker = f.reducedMotion ? 1.0 : .85 + .15 * math.sin(t * 60);
      c.drawLine(
        a,
        b,
        Paint()
          ..color = _laserRed.withAlpha((70 * fire).round())
          ..strokeWidth = 16 * k,
      );
      c.drawLine(
        a,
        b,
        Paint()
          ..color = _laserRed.withAlpha((230 * fire * flicker).round())
          ..strokeWidth = 5 * k,
      );
      c.drawLine(
        a,
        b,
        Paint()
          ..color = _laserCore.withAlpha((240 * fire).round())
          ..strokeWidth = 1.6 * k,
      );
    }
    final node = Paint()..color = _laserRed.withAlpha(200);
    c.drawCircle(vertical ? a : Offset(6 * k, a.dy), 3.5 * k, node);
    c.drawCircle(vertical ? b : Offset(w - 6 * k, b.dy), 3.5 * k, node);
  }

  /// A visitor perches on each side in turn, charges, and spits at the ball.
  void visitors() {
    const length = 6.0;
    final ball = f.ball;
    for (final side in [0, 1]) {
      final shifted = t + side * length / 2;
      final n = (shifted / length).floor();
      final local = shifted - n * length;
      final presence = _presence(local, length, .6, .7);
      if (presence <= 0) continue;
      final kind =
          LateEnemyKind.values[(n * 2 + side) % LateEnemyKind.values.length];
      final visitor = f.scene.visitor(kind, side)..age = local;
      final enter = (1 - presence) * 46 * k * (side == 0 ? -1 : 1);
      final perch = f.at(side == 0 ? .1 : .9, side == 0 ? .32 : .44);
      final p = perch + Offset(enter, math.sin(t * 1.4 + side) * 4 * k);
      c.saveLayer(
        Rect.fromCircle(center: p, radius: 70 * k),
        Paint()..color = Color.fromRGBO(255, 255, 255, .85 * presence),
      );
      c.translate(p.dx, p.dy);
      c.scale(1.05 * k);
      paintLateEnemyBody(
        c,
        visitor,
        origin: Offset.zero,
        target: (ball - p) / k,
        ink: Colors.white,
        reducedMotion: f.reducedMotion,
      );
      c.restore();
      // Once its warning ring fills it spits one shot, which fizzles out
      // well before it reaches the ball.
      const fireAt = InfiniteTuning.lateEnemyWarning, flight = 1.1;
      final u = (local - fireAt) / flight;
      if (u > 0 && u < 1) {
        final color = _visitorShot[kind.index];
        final from = p + (ball - p) * .12;
        final to = p + (ball - p) * .62;
        final fade = math.min(1.0, (1 - u) * 3);
        for (var trail = 3; trail >= 0; trail--) {
          final at = Offset.lerp(from, to, math.max(0.0, u - trail * .045))!;
          f.shot(at, (3.6 - trail * .6) * k, color, fade * (1 - trail * .22));
        }
      }
    }
  }

  /// Where the boss of the slot starting at [start] hovers at [time], and how
  /// present it is: it swoops in, hovers, and rises away.
  (Offset, double) _bossAt(double start, double time) {
    final local = time - start;
    final presence = _presence(local, _bossSlot, 1.1, 1.1);
    final arriving = local < _bossSlot / 2;
    return (
      f.at(.5 + math.sin(time * .45) * .2, .14) +
          Offset(
            0,
            math.sin(time * 1.3) * 5 * k -
                (1 - presence) * (arriving ? 70 : 90) * k,
          ),
      presence,
    );
  }

  /// Every boss takes a turn overhead, swooping in, hovering and rising away
  /// while it rains fans of shots that fade before they reach the ball.
  void boss() {
    final n = (t / _bossSlot).floor();
    final start = n * _bossSlot;
    final local = t - start;
    final (p, presence) = _bossAt(start, t);
    if (presence <= 0) return;
    final kind = _bossOrder[n % _bossOrder.length];
    final (glow, core) = bossAccents(kind);
    const volleyGap = 1.3, life = 1.1;
    for (var volley = 0; volley < 5; volley++) {
      final fired = 1.6 + volley * volleyGap;
      final age = local - fired;
      if (age < 0 || age > life || fired > _bossSlot - 1.6) continue;
      final (origin, _) = _bossAt(start, start + fired);
      final fade = math.min(1.0, (life - age) * 3);
      for (var spread = -1; spread <= 1; spread++) {
        final angle =
            math.pi / 2 + spread * .5 + (volley.isEven ? 0 : .22) - .11;
        final at =
            origin +
            Offset(math.cos(angle), math.sin(angle)) * (30 + age * 120) * k;
        f.shot(at, 4 * k, spread == 0 ? core : glow, fade * presence);
      }
    }
    final boss = f.scene.boss(kind)..age = 2.6 + local;
    c.saveLayer(
      Rect.fromCenter(center: p, width: 380 * k, height: 320 * k),
      Paint()..color = Color.fromRGBO(255, 255, 255, .8 * presence),
    );
    c.translate(p.dx, p.dy);
    c.scale(.8 * k);
    paintBossBody(c, boss, ink: Colors.white, reducedMotion: f.reducedMotion);
    c.restore();
  }
}

/// Classic: a warm board of holes drifting by. Targets light in turn, a ball
/// rolls into each one and earns a star, and level stars twinkle around.
class _ClassicScene {
  _ClassicScene(this.f);
  final _Frame f;

  static const _far = 10, _near = 12, _litLength = 3.2;

  Canvas get c => f.c;
  double get t => f.t;
  double get w => f.w;
  double get h => f.h;
  double get k => f.k;

  void paint() {
    f.sky(const [Color(0xFF241D12), Color(0xFF17231F), Color(0xFF0F1C1A)]);
    f.glow(f.ball, w * .8, const Color(0xFFD9AE65).withAlpha(36));
    dots();
    for (var i = 0; i < _far; i++) {
      hole(farHole(i, t), .75);
    }
    // A veil of the board colour pushes the far holes back.
    c.drawRect(
      Offset.zero & f.size,
      Paint()..color = const Color(0xFF17201B).withAlpha(120),
    );
    final lit = litTarget();
    for (var i = 0; i < _near; i++) {
      // Every other hole is a numbered target, spread over the whole grid.
      final number = i.isEven ? i ~/ 2 + 1 : null;
      hole(nearHole(i, t), 1.35, number: number, lit: lit == i);
    }
    // A soft veil keeps the mode label under the platform easy to read.
    final label = f.at(.5, .86);
    final veil = Rect.fromCenter(
      center: label,
      width: w * .9,
      height: f.stage.height * .42,
    );
    c.drawOval(
      veil,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF141C18).withAlpha(235),
            const Color(0xFF141C18).withAlpha(0),
          ],
        ).createShader(veil),
    );
    if (lit != null) rollingBall(lit);
    stars();
  }

  /// A faint dot grid that moves with the near holes, like the board's grain.
  void dots() {
    final gap = 30 * k;
    final offset = (t * 13 * k) % gap;
    final points = <Offset>[];
    for (var y = -offset; y < h; y += gap) {
      for (var x = gap / 2; x < w; x += gap) {
        points.add(Offset(x, y));
      }
    }
    c.drawPoints(
      PointMode.points,
      points,
      Paint()
        ..color = const Color(0x1FF2ECDD)
        ..strokeWidth = 2 * k
        ..strokeCap = StrokeCap.round,
    );
  }

  Offset farHole(int i, double time) {
    final span = h + 80;
    return Offset(
      w * (.06 + .88 * _hash(i + 500)),
      (_hash(i + 600) * span - time * 7 * k) % span - 40,
    );
  }

  Offset nearHole(int i, double time) {
    final span = h + 100;
    // Spread the near holes over a loose grid so none overlap.
    final column = i % 3, row = i ~/ 3;
    final x = w * (.17 + column * .33 + (_hash(i + 700) - .5) * .16);
    final y = span * (row / 4 + (_hash(i + 800) - .5) * .12);
    return Offset(x, (y - time * 13 * k) % span - 50);
  }

  /// Targets light one after another, among those out in the open stage:
  /// never behind the ball, the header or the footer.
  int? litTarget() {
    final n = (t / _litLength).floor();
    final start = n * _litLength;
    final top = f.at(0, .08).dy, bottom = f.at(0, .55).dy;
    final visible = [
      for (var i = 0; i < _near; i += 2)
        if (nearHole(i, start) case final p
            when p.dy > top &&
                p.dy < bottom &&
                (p.dx - f.ball.dx).abs() > 80 * k)
          i,
    ];
    if (visible.isEmpty) return null;
    return visible[n % visible.length];
  }

  void hole(Offset p, double scale, {int? number, bool lit = false}) {
    if (p.dy < -40 || p.dy > h + 40) return;
    final opening = 10.4 * scale * k, rim = opening + 2.4 * k;
    if (lit) {
      final pulse = f.reducedMotion ? .5 : (math.sin(t * 3.5) + 1) / 2;
      f.glow(p, rim + 26 * k, const Color(0xFFEAFFF3).withAlpha(110));
      c.drawCircle(
        p,
        rim + (5.2 + pulse * 2) * k,
        Paint()
          ..color = const Color(0xA0EAFFF3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .9 * k,
      );
      final tick = Paint()
        ..color = const Color(0xFFEAFFF3)
        ..strokeWidth = 1.5 * k;
      for (var i = 0; i < 4; i++) {
        final angle = i * math.pi / 2 + t * .4;
        final d = Offset(math.cos(angle), math.sin(angle));
        c.drawLine(p + d * (rim + 9 * k), p + d * (rim + 12.5 * k), tick);
      }
    }
    c.drawCircle(
      p + Offset(0, 1.5 * k),
      rim + .7 * k,
      Paint()..color = const Color(0xFFFFE9B7),
    );
    c.drawCircle(
      p,
      rim,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF77542F), Color(0xFFC29251)],
        ).createShader(Rect.fromCircle(center: p, radius: rim)),
    );
    c.drawCircle(p, opening, Paint()..color = const Color(0xFF192F2D));
    c.drawCircle(
      p - Offset(0, 2 * scale * k),
      opening * .77,
      Paint()..color = const Color(0xFF102422),
    );
    if (lit) {
      c.drawCircle(
        p,
        opening + 1.9 * k,
        Paint()
          ..color = const Color(0xFFDCFAD9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * k,
      );
    }
    if (number != null) {
      final text = f.scene.label(
        'h$number$lit${k.toStringAsFixed(2)}',
        '$number'.padLeft(2, '0'),
        TextStyle(
          color: lit ? const Color(0xFFE7FFD7) : const Color(0xFFD9AE65),
          fontFamily: 'sans-serif',
          fontSize: 9.5 * k,
          fontWeight: FontWeight.w700,
        ),
      );
      text.paint(c, p - Offset(text.width / 2, text.height / 2));
    }
  }

  /// A ball rolls in from a side, drops into the lit target, and the hole
  /// flashes and gives up a star before the next one lights.
  void rollingBall(int target) {
    final n = (t / _litLength).floor();
    final local = t - n * _litLength;
    final goal = nearHole(target, t);
    // It enters on the target's own side, so it never crosses the ball.
    final fromLeft = goal.dx < f.ball.dx;
    final start = Offset(
      fromLeft ? -14 * k : w + 14 * k,
      f.at(0, .1 + .4 * _hash(n * 5 + 9)).dy,
    );
    final radius = 10.5 * k;
    final control = Offset(
      (start.dx + goal.dx) / 2,
      math.min(start.dy, goal.dy) - 50 * k,
    );
    if (local < 1.9) {
      // A soft trail of where it has just been.
      final trail = Paint();
      for (var step = 5; step >= 1; step--) {
        final u = _ease(math.max(0.0, local - step * .05) / 1.9);
        trail.color = const Color(
          0xFFF2ECDD,
        ).withValues(alpha: .16 * (1 - step / 6));
        c.drawCircle(
          _bezier(start, control, goal, u),
          radius * (1 - step * .08),
          trail,
        );
      }
      ball(_bezier(start, control, goal, _ease(local / 1.9)), radius);
    } else if (local < 2.3) {
      final u = (local - 1.9) / .4;
      ball(goal + Offset(0, 2 * k * u), radius * (1 - u));
    }
    if (local > 2.0 && local < 2.9) {
      final u = (local - 2.0) / .9;
      c.drawCircle(
        goal,
        (16 + 26 * u) * k,
        Paint()
          ..color = const Color(0xFFEAFFF3).withAlpha((200 * (1 - u)).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * k,
      );
    }
    // The sunk ball earns a star that springs out of the hole and floats up.
    if (local > 2.1) {
      final u = (local - 2.1) / (_litLength - 2.1);
      final grow = Curves.easeOutBack.transform((u / .35).clamp(0.0, 1.0));
      final fade = _ease((1 - u) / .3);
      final scale = math.min(grow, fade) * .95 * k;
      if (scale > .02) {
        c.save();
        c.translate(goal.dx, goal.dy - 46 * k * _ease(u));
        c.rotate(math.sin(u * math.pi * 2) * .25);
        c.scale(scale);
        paintLevelStar(c, Offset.zero, 1 - u);
        c.restore();
      }
    }
  }

  Offset _bezier(Offset a, Offset b, Offset d, double u) =>
      a * ((1 - u) * (1 - u)) + b * (2 * (1 - u) * u) + d * (u * u);

  void ball(Offset p, double radius) {
    if (radius <= .5) return;
    c.drawCircle(
      p + Offset(0, radius * .35),
      radius,
      Paint()..color = Colors.black.withAlpha(70),
    );
    c.drawCircle(
      p,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.35, -.4),
          colors: [Color(0xFFFFFFFF), Color(0xFFF2ECDD), Color(0xFFB9AC92)],
          stops: [0, .45, 1],
        ).createShader(Rect.fromCircle(center: p, radius: radius)),
    );
  }

  /// Level stars pop up in the open stage, twinkle, and shrink away: across
  /// the top, or down the sides of the ball.
  void stars() {
    const length = 4.4, slots = 4;
    for (var slot = 0; slot < slots; slot++) {
      final shifted = t + slot * length / slots;
      final n = (shifted / length).floor();
      final local = shifted - n * length;
      final grow = Curves.easeOutBack.transform((local / .45).clamp(0.0, 1.0));
      final shrink = _ease((length - local) / .5);
      final scale = math.min(grow, shrink) * .85 * k;
      if (scale <= .02) continue;
      final seed = n * 13 + slot;
      // Each slot owns a corner of the open stage, so stars never pile up:
      // top left, top right, then down the left and right of the ball.
      final x = .06 + .16 * _hash(seed);
      final p = switch (slot) {
        0 => f.at(.08 + .3 * _hash(seed), .03 + .14 * _hash(seed + 3)),
        1 => f.at(.62 + .3 * _hash(seed), .03 + .14 * _hash(seed + 3)),
        2 => f.at(x, .26 + .26 * _hash(seed + 3)),
        _ => f.at(1 - x, .26 + .26 * _hash(seed + 3)),
      };
      final pulse = f.reducedMotion ? .5 : (math.sin(t * 4 + slot) + 1) / 2;
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(math.sin(t * 1.2 + slot) * .2);
      c.scale(scale);
      paintLevelStar(c, Offset.zero, pulse);
      c.restore();
    }
  }
}

/// Merge: numbered balls float up in lanes, a snake of numbers glides across
/// the top, and matching pairs down the sides slide together and combine
/// with a pop.
class _MergeScene {
  _MergeScene(this.f);
  final _Frame f;

  static const _background = Color(0xFF1A1630);
  static const _values = [2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048];

  Canvas get c => f.c;
  double get t => f.t;
  double get w => f.w;
  double get h => f.h;
  double get k => f.k;

  void paint() {
    f.sky(const [Color(0xFF241A3C), Color(0xFF1A1630), Color(0xFF101827)]);
    f.glow(
      f.at(.75 + .05 * math.sin(t * .12), .1),
      w * .7,
      const Color(0xFFB0457E).withAlpha(60),
    );
    f.glow(
      f.at(.2 + .05 * math.cos(t * .1), .7),
      w * .65,
      const Color(0xFF3D5BC0).withAlpha(60),
    );
    drifting(far: true);
    drifting(far: false);
    snake();
    merges();
  }

  void drifting({required bool far}) {
    final count = far ? 8 : 5;
    final speed = (far ? 9 : 16) * k;
    final radius = (far ? 11 : 16) * k;
    final span = h + 80;
    // Each ball keeps to its own lane, so balls of one layer never overlap.
    final lane = w / count;
    for (var i = 0; i < count; i++) {
      final seed = i + (far ? 900 : 1000);
      final y = (_hash(seed) * span - t * speed) % span - 40;
      final x =
          lane * (i + .5 + (_hash(seed + 50) - .5) * .3) +
          math.sin(t * .5 + seed) * 8 * k;
      orb(
        Offset(x, y),
        _values[(i * 3 + (far ? 1 : 4)) % 7],
        radius,
        far: far,
        // Near balls dim while they pass behind the ball on its stand.
        dim: far ? 0 : _behindBall(Offset(x, y), radius),
      );
    }
  }

  /// How far [p] sits behind the menu ball, from 0 (clear) to 1 (centred).
  double _behindBall(Offset p, double radius) {
    final d = (p - f.ball).distance;
    final clear = 90 * k + radius;
    return d >= clear ? 0 : 1 - d / clear;
  }

  /// A chain of numbers, largest at its head, glides along a wave.
  void snake() {
    const chain = [64, 32, 16, 8, 4];
    final radius = 14 * k, gap = radius * 2.15;
    final span = w + gap * chain.length + 60 * k;
    final head = (t * 38 * k) % span - 30 * k;
    final y = f.at(0, .1).dy;
    for (var i = chain.length - 1; i >= 0; i--) {
      final x = head - i * gap;
      orb(
        Offset(x, y + math.sin(x / (60 * k) + t * .6) * 10 * k),
        chain[i],
        radius,
      );
    }
  }

  /// Matching pairs down each side of the ball slide together and combine
  /// into the next number.
  void merges() {
    const length = 6.0;
    const spots = [(.1, .3), (.9, .36)];
    for (var a = 0; a < spots.length; a++) {
      final shifted = t + a * length / 2;
      final n = (shifted / length).floor();
      final local = shifted - n * length;
      final value = _values[(n + a * 3) % 8];
      final center = f.at(
        spots[a].$1,
        spots[a].$2 + (_hash(n * 5 + a) - .5) * .12,
      );
      final radius = 15 * k;
      if (local < 3.2) {
        final appear = _ease(local / .5);
        // They glide together until they touch, then combine.
        final gap = (1 - _ease(local / 3.2)) * 40 * k + radius;
        for (final side in [-1.0, 1.0]) {
          orb(
            center + Offset(math.sin(local * 3 + side) * 3 * k, side * gap),
            value,
            radius * appear,
          );
        }
      } else {
        final since = local - 3.2;
        final pop = since < .35
            ? 1 + .35 * math.sin(since / .35 * math.pi)
            : _ease((length - local) / .6);
        orb(center, value * 2, radius * 1.15 * pop, match: since < 1.2);
        if (since < .9) burst(center, radius * 1.15, since / .9);
      }
    }
  }

  void burst(Offset center, double radius, double u) {
    final fade = (1 - u).clamp(0.0, 1.0);
    c.drawCircle(
      center,
      radius + 28 * k * u,
      Paint()
        ..color = const Color(0xFFFFF4C9).withAlpha((210 * fade).round())
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * k,
    );
    final spark = Paint()
      ..color = const Color(0xFFFFF4C9).withAlpha((230 * fade).round())
      ..strokeWidth = 2 * k
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + .3;
      final d = Offset(math.cos(angle), math.sin(angle));
      final inner = radius + 10 * k + 20 * k * u;
      c.drawLine(center + d * inner, center + d * (inner + 6 * k), spark);
    }
  }

  /// The game's numbered ball, with cached text. Far balls sink toward the
  /// background colour instead of using layers.
  void orb(
    Offset p,
    int value,
    double radius, {
    bool far = false,
    bool match = false,
    double dim = 0,
  }) {
    if (radius <= .5) return;
    if (p.dx < -radius * 2 || p.dx > w + radius * 2) return;
    if (p.dy < -radius * 2 || p.dy > h + radius * 2) return;
    final tint = math.max(far ? .5 : 0.0, dim * .7);
    Color sink(Color color) => Color.lerp(color, _background, tint)!;
    if (match) {
      c.drawCircle(
        p,
        radius + 4 * k,
        Paint()
          ..color = const Color(0xFFFFF4C9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * k,
      );
    }
    c.drawCircle(
      p + Offset(0, 2 * k),
      radius,
      Paint()..color = Colors.black.withAlpha(tint > 0 ? 30 : 55),
    );
    c.drawCircle(p, radius, Paint()..color = sink(numberColor(value)));
    c.drawCircle(
      p - Offset(radius * .28, radius * .35),
      radius * .14,
      Paint()..color = sink(Colors.white).withAlpha(tint > 0 ? 40 : 70),
    );
    // Text is laid out once per value and shade, then scaled to the ball.
    final shade = (tint * 4).round();
    final text = f.scene.label(
      'o$value-$shade',
      formatMergeNumber(value),
      TextStyle(
        fontFamily: 'sans-serif',
        fontSize: 20,
        fontWeight: FontWeight.w900,
        color: Color.lerp(Colors.white, _background, shade / 4)!,
      ),
    );
    final scale = math.min(radius * .95 / 20, radius * 1.7 / text.width);
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(scale);
    text.paint(c, Offset(-text.width / 2, -text.height / 2));
    c.restore();
  }
}
