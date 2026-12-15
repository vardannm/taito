import 'dart:math' as math;
import 'merge_difficulty.dart';

class MergeCoin {
  MergeCoin(this.x, this.y, this.value);
  final double x;
  double y;
  final int value;
}

String formatMergeNumber(int value) {
  const suffixes = ['', 'k', 'm', 'b', 't', 'q'];
  var unit = 0;
  var divisor = 1;
  while (unit < suffixes.length - 1 && value >= divisor * 1024) {
    divisor *= 1024;
    unit++;
  }
  return '${value ~/ divisor}${suffixes[unit]}';
}

class NumberOrb {
  NumberOrb(this.x, this.y, this.value);
  final double x;
  double y;
  final int value;
}

class MergeGate {
  MergeGate(
    this.requiredValue, {
    this.y = -24,
    this.scoreAt = MergeDifficulty.gateInterval,
  });
  final int requiredValue, scoreAt;
  double y;
}

/// Values descend from the head into a tapered, downward trailing snake.
class MergeRun {
  double arenaStretch = 1;
  MergeRun({int? seed}) : random = math.Random(seed) {
    assert(MergeDifficulty.startSpeed > 0);
    assert(MergeDifficulty.speedPerDoubling >= 0);
    assert(MergeDifficulty.maxSpeed >= MergeDifficulty.startSpeed);
    assert(MergeDifficulty.waveSpacing > 0);
    assert(
      MergeDifficulty.initialRowSpacing > 0 &&
          MergeDifficulty.initialRowSpacing <= 140,
    );
    assert(
      MergeDifficulty.orbSeparation >= 30 &&
          MergeDifficulty.orbSeparation <= 60,
    );
    assert(MergeDifficulty.rowJitter >= 0 && MergeDifficulty.rowJitter <= 30);
    assert(
      MergeDifficulty.dangerChance >= 0 && MergeDifficulty.dangerChance <= 1,
    );
    assert(
      MergeDifficulty.matchingChance >= 0 &&
          MergeDifficulty.matchingChance <= 1,
    );
    assert(
      MergeDifficulty.secondaryDangerChance >= 0 &&
          MergeDifficulty.secondaryDangerChance <= 1,
    );
    assert(MergeDifficulty.gateInterval > 0);
    assert(MergeDifficulty.gateSpeedBonus >= 0);
    assert(MergeDifficulty.gateCooldownSeconds >= 0);
    assert(
      MergeDifficulty.gateValueOffset >= -8 &&
          MergeDifficulty.gateValueOffset <= 8,
    );
    for (var row = 0; row < 3; row++) {
      _row(90 + row * MergeDifficulty.initialRowSpacing);
    }
  }
  final math.Random random;
  static const platformLeft = 20.0, platformRight = 340.0;
  static const ballRadius = 9.0, segmentSpacing = 20.0;
  static const fallingRadius = 11.0;
  static const gateInterval = MergeDifficulty.gateInterval;
  static const platformWidth = platformRight - platformLeft;
  // Twelve evenly spaced segments, then the tail compresses; fixed so smaller
  // balls change the look, not when a snake counts as full.
  static const maxSegments = 12;
  final segments = <int>[2];
  final orbs = <NumberOrb>[];
  final gates = <MergeGate>[];
  final coins = <MergeCoin>[];
  int coinsCollected = 0, _rows = 0;
  MergeCoin? lastCoin;

  /// One extra coin per doubling, capped to keep repeatable runs bounded.
  int get coinValue => (head.bitLength - 1).clamp(1, 10);
  int score = 0, highest = 2, lastChain = 0, collected = 0, lastMergeScore = 0;
  int nextGateScore = gateInterval, gatesPassed = 0;
  int lastGateValue = 0;
  int? rejectedValue, failedGate;
  double gateCooldown = 0;
  double spawnTime = 0, flash = 0;
  String notice =
      'Collect equal or smaller numbers. Dodge larger numbers. Beat each gate.';
  int get head => segments.first;
  int get tail => segments.last;
  // Long snakes compress instead of ending the run or trapping the head.
  double get spacing => segments.length <= maxSegments
      ? segmentSpacing
      : (maxSegments - 1) * segmentSpacing / (segments.length - 1);
  double get length => 2 * ballRadius + (segments.length - 1) * spacing;
  bool get ended => rejectedValue != null || failedGate != null;
  bool canMerge(int value) => segments.contains(value);
  double get speed =>
      (MergeDifficulty.startSpeed +
              (highest.bitLength - 2) * MergeDifficulty.speedPerDoubling)
          .clamp(MergeDifficulty.startSpeed, MergeDifficulty.maxSpeed);
  double get gateSpeed => speed + MergeDifficulty.gateSpeedBonus;
  double get dangerProbability =>
      MergeDifficulty.dangerChance *
      ((highest.bitLength - 2) / 3).clamp(0.0, 1.0);
  double get secondaryDangerProbability =>
      MergeDifficulty.secondaryDangerChance *
      ((highest.bitLength - 6) / 3).clamp(0.0, 1.0);
  int get gateScoreGap => math.max(gateInterval, head);
  int get upcomingGateValue => gates.isNotEmpty
      ? gates.first.requiredValue
      : gateValueForHead(head, previous: lastGateValue);

  /// Follow the current ball rather than stale score milestones, and never
  /// repeat a cleared gate. A spawned gate keeps its number until contact.
  static int gateValueForHead(int head, {int previous = 0}) => math.max(
    previous * 2,
    math
        .pow(
          2,
          math.max(1, head.bitLength - 2 + MergeDifficulty.gateValueOffset),
        )
        .toInt(),
  );

  final _followerX = <int, double>{};
  double get tailExtent => (segments.length - 1) * spacing;

  // Only the head collects or collides. The decorative tail follows turns
  // through successive links and never restricts horizontal steering.
  double get minHeadX => platformLeft + ballRadius / arenaStretch;
  double get maxHeadX => platformRight - ballRadius / arenaStretch;
  double segmentX(double headX, int index) {
    var x = headX;
    for (var i = 1; i <= index; i++) {
      x = (_followerX[segments[i]] ?? x).clamp(
        math.max(minHeadX, x - spacing * .65),
        math.min(maxHeadX, x + spacing * .65),
      );
    }
    return x;
  }

  double segmentY(double headY, int index) => headY + index * spacing;

  double segmentRadius(int index) => index == 0
      ? ballRadius
      : math.min(
          spacing * .46,
          (ballRadius - (head.bitLength - segments[index].bitLength) * .7)
              .clamp(6.0, 8.5),
        );

  void _follow(double dt, double fromX, double toX) {
    _followerX.removeWhere((value, _) => !segments.contains(value));
    var previous = fromX;
    for (final value in segments.skip(1)) {
      previous = _followerX.putIfAbsent(value, () => previous);
    }
    // Small simulation steps make the delay consistent across frame rates.
    final duration = math.min(dt, .1);
    final steps = (duration * 120).ceil();
    final response = 1 - math.exp(-12 * duration / steps);
    for (var tick = 1; tick <= steps; tick++) {
      previous = fromX + (toX - fromX) * tick / steps;
      for (final value in segments.skip(1)) {
        final x = _followerX[value]!;
        previous = (x + (previous - x) * response)
            .clamp(previous - spacing * .65, previous + spacing * .65)
            .clamp(minHeadX, maxHeadX);
        _followerX[value] = previous;
      }
    }
  }

  /// Clear the fatal contact and give the player a fresh approach. A failed
  /// gate returns at the top with the same value; it still has to be beaten.
  void continueRun() {
    rejectedValue = failedGate = null;
    orbs.clear();
    for (final gate in gates) {
      gate.y = -24;
    }
    spawnTime = 0;
    flash = 0;
    notice = 'BACK IN PLAY · Keep merging!';
  }

  void collect(int value) {
    if (ended) return;
    if (value > head) {
      rejectedValue = value;
      notice =
          '$value is larger than your main ball ($head). Dodge larger numbers.';
      return;
    }
    lastChain = lastMergeScore = 0;
    collected++;
    // Carry through every equal value anywhere in the tail.
    var match = segments.indexOf(value);
    while (match >= 0) {
      segments.removeAt(match);
      value *= 2;
      score += value;
      lastMergeScore += value;
      lastChain++;
      match = segments.indexOf(value);
    }
    segments.add(value);
    segments.sort((a, b) => b.compareTo(a));
    _followerX.removeWhere((value, _) => !segments.contains(value));
    highest = math.max(highest, head);
    flash = .8;
    notice = lastChain > 1
        ? '$lastChain CHAIN!  +$lastMergeScore'
        : lastChain == 1
        ? 'MERGED ${formatMergeNumber(value)}'
        : 'Collect ${formatMergeNumber(tail)} to start a chain';
  }

  void _row(double y) {
    _rows++;
    if (_rows % 3 == 0 && gates.every((g) => (g.y - (y - 55)).abs() > 80)) {
      // Offset from number rows so the small gold pickup stays readable.
      coins.add(
        MergeCoin(
          minHeadX + random.nextDouble() * (maxHeadX - minHeadX),
          y - 55,
          coinValue,
        ),
      );
    }
    // One guaranteed tail match; two dangerous choices become possible later.
    // Keep the matching pickup reachable and all choices separated.
    final safeX = minHeadX + random.nextDouble() * (maxHeadX - minHeadX);
    final xs = <double>[safeX];
    for (var i = 1; i < 3; i++) {
      final choices = <double>[];
      for (var x = 36.0; x <= 324; x += 4) {
        if (xs.every(
          (other) => (other - x).abs() >= MergeDifficulty.orbSeparation,
        ))
          choices.add(x);
      }
      xs.add(choices[random.nextInt(choices.length)]);
    }
    for (var i = 0; i < xs.length; i++) {
      final dangerous = i == 2
          ? random.nextDouble() < dangerProbability
          : i == 1 && random.nextDouble() < secondaryDangerProbability;
      final value = i == 0
          ? tail
          : dangerous
          ? head * (random.nextBool() ? 2 : 4)
          : i == 1 && random.nextDouble() < MergeDifficulty.matchingChance
          ? segments[random.nextInt(segments.length)]
          : math
                .pow(2, 1 + random.nextInt(math.max(1, head.bitLength - 1)))
                .toInt();
      orbs.add(
        NumberOrb(
          xs[i],
          y + random.nextDouble() * MergeDifficulty.rowJitter,
          value,
        ),
      );
    }
  }

  double? _contact(
    double ax,
    double ay,
    double bx,
    double by,
    double x,
    double y,
    double travel,
    double radius,
  ) {
    final ox = (ax - x) * arenaStretch, oy = ay - y;
    final dx = (bx - ax) * arenaStretch, dy = by - ay - travel;
    final length = dx * dx + dy * dy;
    final c = ox * ox + oy * oy - radius * radius;
    if (c <= 0) return 0;
    if (length <= 0) return null;
    final dot = ox * dx + oy * dy, disc = dot * dot - length * c;
    if (disc < 0) return null;
    final t = (-dot - math.sqrt(disc)) / length;
    return t >= 0 && t <= 1 ? t : null;
  }

  void step(double dt, double ax, double ay, double bx, double by) {
    if (ended || !dt.isFinite || dt <= 0) return;
    _follow(dt, ax, bx);
    flash = math.max(0, flash - dt);
    final fallingSpeed = speed;
    final waveInterval = MergeDifficulty.waveSpacing / fallingSpeed;
    final travel = fallingSpeed * dt;
    final contacts = <(double, NumberOrb?, MergeGate?, MergeCoin?)>[];
    for (final coin in coins) {
      final contact = _contact(
        ax,
        ay,
        bx,
        by,
        coin.x,
        coin.y,
        travel,
        ballRadius + 6.6,
      );
      coin.y += travel;
      if (contact != null) contacts.add((contact, null, null, coin));
    }
    for (final orb in orbs) {
      final contact = _contact(
        ax,
        ay,
        bx,
        by,
        orb.x,
        orb.y,
        travel,
        ballRadius + fallingRadius,
      );
      orb.y += travel;
      if (contact != null) contacts.add((contact, orb, null, null));
    }
    for (final gate in gates) {
      final from = ay - gate.y, to = by - (gate.y + gateSpeed * dt);
      const radius = ballRadius + 3;
      double? contact;
      if (from.abs() <= radius) {
        contact = 0;
      } else if (from > radius && to <= radius) {
        contact = (from - radius) / (from - to);
      } else if (from < -radius && to >= -radius) {
        contact = (-radius - from) / (to - from);
      }
      gate.y += gateSpeed * dt;
      if (contact != null) contacts.add((contact, null, gate, null));
    }
    contacts.sort((a, b) {
      final order = a.$1.compareTo(b.$1);
      // A gate check takes priority at exactly simultaneous contact.
      if (order != 0) return order;
      if ((a.$4 != null) != (b.$4 != null)) return a.$4 != null ? 1 : -1;
      if ((a.$3 != null) == (b.$3 != null)) return 0;
      return a.$3 != null ? -1 : 1;
    });
    var clearedGate = false;
    double? gateClearAt;
    for (final contact in contacts) {
      if (contact.$4 != null) {
        final coin = contact.$4!;
        coinsCollected += coin.value;
        lastCoin = coin;
        coins.remove(coin);
        continue;
      }
      if (contact.$3 != null) {
        final gate = contact.$3!;
        if (head <= gate.requiredValue) {
          failedGate = gate.requiredValue;
          notice =
              'Gate ${gate.requiredValue}: your main ball ($head) must be greater.';
          return;
        }
        gates.remove(gate);
        gatesPassed++;
        clearedGate = true;
        gateCooldown = MergeDifficulty.gateCooldownSeconds;
        gateClearAt = contact.$1;
        flash = .8;
        notice = 'GATE ${gate.requiredValue} CLEARED';
        continue;
      }
      collect(contact.$2!.value);
      orbs.remove(contact.$2);
      if (ended) return;
    }
    orbs.removeWhere((orb) => orb.y > 580);
    coins.removeWhere((coin) => coin.y > 580);
    // Score gained while a gate was approaching is not a queue of old gates.
    // Start the next milestone after all pickups in this tick have resolved.
    if (clearedGate) nextGateScore = score + gateScoreGap;
    gateCooldown = math.max(0, gateCooldown - dt * (1 - (gateClearAt ?? 0)));
    if (score >= nextGateScore && gates.isEmpty && gateCooldown == 0) {
      lastGateValue = upcomingGateValue;
      gates.add(MergeGate(lastGateValue, scoreAt: score));
      coins.removeWhere((coin) => (coin.y - gates.last.y).abs() < 80);
      nextGateScore = score + gateScoreGap;
    }
    spawnTime += dt;
    while (spawnTime >= waveInterval) {
      spawnTime -= waveInterval;
      // Retain fractional progress and move waves by their actual age, so
      // splitting the same elapsed time into different frames does not drift.
      _row(42 + spawnTime * fallingSpeed);
    }
    orbs.removeWhere((orb) => orb.y > 580);
  }
}
