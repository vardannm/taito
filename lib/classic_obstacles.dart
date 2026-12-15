import 'dart:math' as math;
import 'infinite_progress.dart' show circleContact;

/// A soft, permanent obstacle. Contact redirects the ball and costs no heart.
class ClassicBumper {
  const ClassicBumper(this.x, this.y, {this.radius = 18, this.kick = 85});
  final double x, y, radius, kick;

  bool contains(double px, double py, double padding, {double stretch = 1}) =>
      math.pow((px - x) * stretch, 2) + math.pow(py - y, 2) <
      math.pow(radius + padding, 2);

  SolidContact? contact(
    double ax,
    double ay,
    double bx,
    double by, {
    double stretch = 1,
    double ballRadius = 7,
  }) {
    final r = radius + ballRadius;
    final t = circleContact(ax, ay, bx, by, x, y, r, xScale: stretch);
    if (t == null) return null;
    var nx = (ax + (bx - ax) * t - x) * stretch;
    var ny = ay + (by - ay) * t - y;
    final length = math.sqrt(nx * nx + ny * ny);
    if (length < .00001) {
      nx = 0;
      ny = 1;
    } else {
      nx /= length;
      ny /= length;
    }
    final movingAway = (bx - ax) * stretch * nx + (by - ay) * ny >= 0;
    if (t == 0 &&
        movingAway &&
        !contains(ax, ay, ballRadius - .1, stretch: stretch))
      return null;
    return SolidContact(
      t,
      x + nx * (r + .05) / stretch,
      y + ny * (r + .05),
      nx,
      ny,
    );
  }
}

/// A harmless spring shutter. Closed bars rebound the ball; the lit countdown
/// shows the next open/close transition.
/// A closing shutter stays open for a ball already crossing it.
class ClassicGate {
  const ClassicGate(
    this.x,
    this.y, {
    this.length = 140,
    this.vertical = false,
    this.period = 7,
    this.openSeconds = 4,
    this.phase = 0,
    this.warningSeconds = 1,
    this.kick = 75,
  }) : assert(period > openSeconds),
       assert(openSeconds > warningSeconds),
       assert(warningSeconds > 0),
       assert(length > 0);
  final double x, y, length, period, openSeconds, phase, warningSeconds, kick;
  final bool vertical;
  static const thickness = 6.0;

  double cycleAt(double time) => (time + phase) % period;
  bool openAt(double time) => cycleAt(time) < openSeconds;
  bool warningAt(double time) =>
      openAt(time) && openSeconds - cycleAt(time) <= warningSeconds;
  double remainingAt(double time) =>
      openAt(time) ? openSeconds - cycleAt(time) : period - cycleAt(time);

  bool contains(double px, double py, double padding, {double stretch = 1}) {
    final halfX = vertical ? thickness / 2 / stretch : length / 2;
    final halfY = vertical ? length / 2 : thickness / 2;
    return (px - x).abs() <= halfX + padding / stretch &&
        (py - y).abs() <= halfY + padding;
  }

  SolidContact? contact(
    double ax,
    double ay,
    double bx,
    double by, {
    double stretch = 1,
    double ballRadius = 7,
  }) {
    final hx = (vertical ? thickness / 2 : length * stretch / 2) + ballRadius;
    final hy = (vertical ? length / 2 : thickness / 2) + ballRadius;
    final ox = (ax - x) * stretch, oy = ay - y;
    final dx = (bx - ax) * stretch, dy = by - ay;
    var enter = 0.0, exit = 1.0, nx = 0.0, ny = 0.0;
    if (ox.abs() <= hx && oy.abs() <= hy) {
      // Recover a numerical overlap at the nearest face without trapping it.
      if (hx - ox.abs() < hy - oy.abs()) {
        nx = ox < 0 ? -1 : 1;
      } else {
        ny = oy < 0 ? -1 : 1;
      }
      if (dx * nx + dy * ny >= 0) return null;
      return SolidContact(
        0,
        nx == 0 ? ax : x + nx * (hx + .05) / stretch,
        ny == 0 ? ay : y + ny * (hy + .05),
        nx,
        ny,
      );
    }
    for (final (origin, delta, half, horizontal) in [
      (ox, dx, hx, true),
      (oy, dy, hy, false),
    ]) {
      if (delta.abs() < 1e-9) {
        if (origin.abs() > half) return null;
        continue;
      }
      final a = (-half - origin) / delta, b = (half - origin) / delta;
      final near = math.min(a, b), far = math.max(a, b);
      if (near > enter) {
        enter = near;
        nx = horizontal ? (delta > 0 ? -1 : 1) : 0;
        ny = horizontal ? 0 : (delta > 0 ? -1 : 1);
      }
      exit = math.min(exit, far);
      if (enter > exit) return null;
    }
    if (enter < 0 || enter > 1 || nx == 0 && ny == 0) return null;
    return SolidContact(
      enter,
      ax + (bx - ax) * enter + nx * .05 / stretch,
      ay + (by - ay) * enter + ny * .05,
      nx,
      ny,
    );
  }
}

class SolidContact {
  const SolidContact(this.fraction, this.x, this.y, this.nx, this.ny);
  final double fraction, x, y, nx, ny;
}
