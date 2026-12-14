import 'dart:math' as math;
import 'infinite_progress.dart';

enum HazardKind { formingHole, movingHole, laser, platformGap }

enum HazardMotion { legacy, stationary, horizontal, vertical, circle, oval }

enum LaserOrientation { vertical, horizontal }

/// Screen-space hazards keep their full warning visible before activation.
/// Opened forming holes are anchored in world space, including manual camera movement.
class SpecialHazard {
  double arenaStretch = 1;
  SpecialHazard(
    this.kind, {
    required this.x,
    required this.y,
    this.warningSeconds = 2.0,
    this.liveSeconds = 3.0,
    this.sweeping = false,
    this.zigzag = false,
    this.motion = HazardMotion.legacy,
    this.orientation = LaserOrientation.vertical,
    this.radiusX = 40,
    this.radiusY = 25,
    this.period = 4,
    this.phase = 0,
    this.dashLength = 0,
    this.dashGap = 30,
    this.dashSpeed = 0,
    this.laserBottom = 537,
    double? cameraOffset,
  }) : assert(period > 0),
       originX = x,
       originY = y,
       _lastCameraOffset = cameraOffset {
    if (motion != HazardMotion.legacy) _positionAt(0);
  }
  final HazardKind kind;
  final bool sweeping, zigzag;
  final double originX, originY, warningSeconds, liveSeconds;
  final HazardMotion motion;
  final LaserOrientation orientation;
  final double radiusX, radiusY, period, phase;

  /// A dashed laser lights only [dashLength]-long stretches with [dashGap]
  /// openings between them, sliding [dashSpeed] units a second along the beam
  /// (negative: up or left). A [dashLength] of 0 is the classic solid beam.
  final double dashLength, dashGap, dashSpeed;
  bool get dashed => kind == HazardKind.laser && dashLength > 0;

  /// Where a vertical beam ends. 537 reaches the bottom of the board;
  /// [startClearBottom] keeps the ball's launch spot out of the beam.
  final double laserBottom;
  static const startClearBottom = 470.0;
  double x, y, age = 0;
  double? _worldY, _lastCameraOffset;
  double? get worldY => _worldY;
  double _oldX = 0, _oldY = 0, _from = 0, _until = 0;
  bool get warning => age < warningSeconds;
  bool get expired => age >= warningSeconds + liveSeconds;
  bool get active => !warning && !expired;
  double get countdown => math.max(0, warningSeconds - age);
  double get gapLeft => x - 30;
  double get gapRight => x + 30;

  /// Initial travel after charging; null distinguishes a fixed beam.
  ({double x, double y})? get laserWarningDirection {
    if (kind != HazardKind.laser) return null;
    final direction = switch (motion) {
      HazardMotion.legacy => (sweeping ? 65.0 : 0.0, 0.0),
      HazardMotion.horizontal => (radiusX * math.cos(phase), 0.0),
      HazardMotion.vertical => (0.0, radiusY * math.cos(phase)),
      HazardMotion.circle => (
        -radiusX * math.sin(phase),
        radiusX * math.cos(phase),
      ),
      HazardMotion.oval => (
        -radiusX * math.sin(phase),
        radiusY * math.cos(phase),
      ),
      HazardMotion.stationary => (0.0, 0.0),
    };
    // At an oscillation's turning point, show the direction it will leave in.
    var dx = direction.$1, dy = direction.$2;
    if (dx.abs() + dy.abs() < .00001) {
      if (motion == HazardMotion.horizontal) dx = -radiusX * math.sin(phase);
      if (motion == HazardMotion.vertical) dy = -radiusY * math.sin(phase);
    }
    return dx.abs() + dy.abs() < .00001 ? null : (x: dx, y: dy);
  }

  String get label => switch (kind) {
    HazardKind.formingHole => warning ? 'HOLE OPENING' : 'HOLE OPEN',
    HazardKind.movingHole =>
      motion == HazardMotion.circle
          ? (warning ? 'ORBITING HOLE INCOMING' : 'ORBITING HOLE')
          : zigzag
          ? (warning ? 'ZIGZAG INCOMING' : 'ZIGZAG HOLE')
          : (warning ? 'MOVING HOLE INCOMING' : 'MOVING HOLE'),
    HazardKind.laser =>
      sweeping
          ? (warning ? 'SWEEP LASER CHARGING' : 'SWEEP LASER LIVE')
          : (warning ? 'LASER CHARGING' : 'LASER LIVE'),
    HazardKind.platformGap => warning ? 'PLATFORM BREAKING' : 'GAP OPEN',
  };

  void step(double dt, double scrollSpeed, {double? cameraOffset}) {
    final before = age;
    _oldX = x;
    _oldY = y;
    age += dt;
    _from = ((warningSeconds - before) / dt).clamp(0.0, 1.0);
    _until = ((warningSeconds + liveSeconds - before) / dt).clamp(0.0, 1.0);
    final liveDt = math.max(0.0, _until - _from) * dt;
    if (motion != HazardMotion.legacy) {
      if (liveDt > 0)
        _positionAt((age - warningSeconds).clamp(0.0, liveSeconds));
      return;
    }
    if (kind == HazardKind.formingHole && cameraOffset != null) {
      final previousCamera =
          _lastCameraOffset ?? cameraOffset - scrollSpeed * dt;
      final cameraAtStart =
          previousCamera + (cameraOffset - previousCamera) * _from;
      final cameraAtEnd =
          previousCamera + (cameraOffset - previousCamera) * _until;
      if (liveDt > 0) _worldY ??= y - cameraAtStart;
      if (_worldY != null) {
        _oldY = _worldY! + cameraAtStart;
        y = _worldY! + cameraAtEnd;
      }
    } else if (kind == HazardKind.formingHole ||
        kind == HazardKind.movingHole) {
      y += (zigzag ? scrollSpeed * 1.35 + 35 : scrollSpeed) * liveDt;
    }
    _lastCameraOffset = cameraOffset;
    if (kind == HazardKind.movingHole && liveDt > 0) {
      final liveAge = (age - warningSeconds).clamp(0.0, liveSeconds);
      x =
          originX +
          (zigzag
              ? 125 * (2 / math.pi) * math.asin(math.sin(liveAge * 2.4))
              : 48 * math.sin(liveAge * 2.2));
    }
    if (kind == HazardKind.laser && sweeping && liveDt > 0) {
      final liveAge = (age - warningSeconds).clamp(0.0, liveSeconds);
      x = originX + 65 * math.sin(liveAge * 1.6);
    }
  }

  void _positionAt(double seconds) {
    final angle = phase + seconds * math.pi * 2 / period;
    final offset = switch (motion) {
      HazardMotion.horizontal => (radiusX * math.sin(angle), 0.0),
      HazardMotion.vertical => (0.0, radiusY * math.sin(angle)),
      HazardMotion.circle => (
        radiusX * math.cos(angle),
        radiusX * math.sin(angle),
      ),
      HazardMotion.oval => (
        radiusX * math.cos(angle),
        radiusY * math.sin(angle),
      ),
      _ => (0.0, 0.0),
    };
    x = originX + offset.$1;
    y = originY + offset.$2;
  }

  bool hits(
    double oldX,
    double oldY,
    double newX,
    double newY, {
    double boardTop = 0,
  }) => contact(oldX, oldY, newX, newY, boardTop: boardTop) != null;

  static double laserTop(double boardTop) => boardTop + 33;

  /// Lit stretches of the beam between [low] and [high] along its axis; a
  /// solid beam is a single stretch. Shared by collision and drawing.
  List<(double, double)> laserSegments(double low, double high) {
    if (!dashed) return [(low, high)];
    final cycle = dashLength + math.max(0.0, dashGap);
    final shift = (dashSpeed * age) % cycle;
    return [
      for (var start = low + shift - cycle; start < high; start += cycle)
        if (math.min(high, start + dashLength) > math.max(low, start))
          (math.max(low, start), math.min(high, start + dashLength)),
    ];
  }

  double? contact(
    double oldX,
    double oldY,
    double newX,
    double newY, {
    double boardTop = 0,
  }) {
    if (_until <= _from) return null;
    final ax = oldX + (newX - oldX) * _from;
    final ay = oldY + (newY - oldY) * _from;
    final bx = oldX + (newX - oldX) * _until;
    final by = oldY + (newY - oldY) * _until;
    final double? t;
    if (kind == HazardKind.laser) {
      final horizontal = orientation == LaserOrientation.horizontal;
      // Dashes reach out by the ball's radius (7) along the beam, so a gap
      // lets the ball through only where it truly clears both lit ends.
      final pad = dashed ? 7 / (horizontal ? arenaStretch : 1) : 0;
      double? first;
      for (final (low, high) in laserSegments(
        horizontal ? 24 : laserTop(boardTop),
        horizontal ? 336 : laserBottom,
      )) {
        final hit = horizontal
            ? _rectContact(
                ax,
                ay - _oldY,
                bx,
                by - y,
                low - pad,
                high + pad,
                -10,
                10,
              )
            : _rectContact(
                ax - _oldX,
                ay,
                bx - x,
                by,
                -10 / arenaStretch,
                10 / arenaStretch,
                low - pad,
                high + pad,
              );
        if (hit != null && (first == null || hit < first)) first = hit;
      }
      t = first;
    } else if (kind == HazardKind.platformGap) {
      t = _rectContact(
        ax,
        0,
        bx,
        0,
        gapLeft + 3 / arenaStretch,
        gapRight - 3 / arenaStretch,
        -1,
        1,
      );
    } else {
      t = circleContact(
        ax - _oldX,
        ay - _oldY,
        bx - x,
        by - y,
        0,
        0,
        8.5,
        xScale: arenaStretch,
      );
    }
    return t == null ? null : _from + (_until - _from) * t;
  }

  static double? _rectContact(
    double ax,
    double ay,
    double bx,
    double by,
    double left,
    double right,
    double top,
    double bottom,
  ) {
    var lo = 0.0, hi = 1.0;
    for (final axis in [
      (ax, bx - ax, left, right),
      (ay, by - ay, top, bottom),
    ]) {
      if (axis.$2.abs() < .000001) {
        if (axis.$1 < axis.$3 || axis.$1 > axis.$4) return null;
      } else {
        final a = (axis.$3 - axis.$1) / axis.$2,
            b = (axis.$4 - axis.$1) / axis.$2;
        lo = math.max(lo, math.min(a, b));
        hi = math.min(hi, math.max(a, b));
        if (lo > hi) return null;
      }
    }
    return lo;
  }
}
