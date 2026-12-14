import 'dart:math' as math;
import 'game.dart';
import 'classic_levels.dart';
import 'classic_obstacles.dart';
import 'spiders.dart';
import 'rewards.dart';

/// Fixed Classic layouts and seeded Daily boards with shared gameplay rules.
class ClassicLevels {
  static int get count => classicLevelDefinitions.length;
  static int requiredStars(int level) => (level.clamp(1, count) - 1) * 2;
  static bool isUnlocked(int level, int stars) =>
      level >= 1 && level <= count && stars >= requiredStars(level);
  static final names = List<String>.unmodifiable(
    classicLevelDefinitions.map((level) => level.name),
  );

  static List<Hole> build(int number, {int? dailySeed}) {
    final level = number.clamp(1, count);
    if (dailySeed == null) {
      // Gameplay owns a mutable list; the source definition stays immutable.
      return List<Hole>.of(classicLevelDefinitions[level - 1].holes);
    }
    final random = DailyRandom(dailySeed);
    final slots = level <= 5
        ? [9, 7, 8, 5, 6, 3, 4, 1, 2, 0]
        : ([for (var i = 0; i < 9; i++) i]..shuffle(random));
    if (level > 5) slots.insert(0, 9);
    final result = <Hole>[];
    for (var i = 0; i < 10; i++) {
      for (var attempt = 0; attempt < 1000; attempt++) {
        final x = 44 + random.nextDouble() * 272;
        final y = 54 + slots[i] * 44 + random.nextDouble() * 20 - 10;
        if (result.isNotEmpty && (x - result.last.x).abs() < 75) continue;
        if (result.any(
          (h) => math.pow(h.x - x, 2) + math.pow(h.y - y, 2) < 52 * 52,
        ))
          continue;
        result.add(Hole(x, y, target: i + 1));
        break;
      }
    }
    // Never ship an incomplete sequence if a future daily seed exhausts placement.
    if (result.length != 10) return List<Hole>.of(BalanceGame.holes);
    final trapCount = level <= 30 ? 4 + level : 26 + (level - 31) ~/ 3;
    for (
      var attempt = 0;
      attempt < 3000 && result.length < 10 + trapCount;
      attempt++
    ) {
      final x = 34 + random.nextDouble() * 292;
      final y = 36 + random.nextDouble() * 442;
      if (result.every(
        (h) => math.pow(h.x - x, 2) + math.pow(h.y - y, 2) > 38 * 38,
      )) {
        result.add(Hole(x, y));
      }
    }
    return result;
  }

  static ClassicLevelDefinition definition(int level) =>
      classicLevelDefinitions[level.clamp(1, count) - 1];

  static List<LevelStar> starsFor(List<Hole> board, List<BoardSpider> spiders) {
    final result = <LevelStar>[];
    for (final trap in board.where((h) => h.target == 0)) {
      for (var angle = 0; angle < 8; angle++) {
        final x = trap.x + math.cos(angle * math.pi / 4) * 32;
        final y = trap.y + math.sin(angle * math.pi / 4) * 32;
        if (x < 44 || x > 316 || y < 55 || y > 470) continue;
        if (board.any(
          (h) =>
              math.pow(h.homeX - x, 2) + math.pow(h.homeY - y, 2) <
              math.pow((h.target > 0 ? 34 : 25) + h.extraReach, 2),
        ))
          continue;
        if (spiders.any(
          (s) =>
              math.pow(s.homeX - x, 2) + math.pow(s.homeY - y, 2) <
              math.pow(s.zoneRadius + 12, 2),
        ))
          continue;
        if (result.any(
          (c) => math.pow(c.x - x, 2) + math.pow(c.y - y, 2) < 100 * 100,
        ))
          continue;
        result.add(LevelStar(x, y));
        break;
      }
      if (result.length == 3) break;
    }
    return result;
  }

  static String finaleTitle(int level) => definition(level).finaleTitle;

  static final _starLocations = <int, (double, double)>{};
  static LevelStar starForLevel(int level) {
    final (x, y) = _starLocations.putIfAbsent(level, () {
      final data = definition(level);
      final star = starFor(
        data.holes,
        data.spiders.map((s) => s.create()).toList(),
        bumpers: data.bumpers,
        gates: data.gates,
      );
      return (star.x, star.y);
    });
    return LevelStar(x, y);
  }

  /// A single optional reward in connected space, clear of holes and territories.
  static LevelStar starFor(
    List<Hole> board,
    List<BoardSpider> spiders, {
    List<ClassicBumper> bumpers = const [],
    List<ClassicGate> gates = const [],
  }) {
    const columns = 71, rows = 121;
    bool clear(double x, double y, {bool pickup = false}) =>
        !board.any(
          (h) =>
              math.pow(h.homeX - x, 2) + math.pow(h.homeY - y, 2) <
              math.pow(
                pickup
                    ? (h.target > 0 ? 34 : 25) + h.extraReach
                    : 16 + h.passReach,
                2,
              ),
        ) &&
        !spiders.any(
          (s) =>
              math.pow(s.homeX - x, 2) + math.pow(s.homeY - y, 2) <
              math.pow(s.zoneRadius + 12, 2),
        ) &&
        !bumpers.any((b) => b.contains(x, y, pickup ? 18 : 10)) &&
        !gates.any((g) => g.contains(x, y, pickup ? 18 : 10));
    final visited = List<bool>.filled(columns * rows, false);
    final queue = <int>[120 * columns + 35];
    visited[queue.first] = true;
    for (var head = 0; head < queue.length; head++) {
      final cell = queue[head], cx = cell % columns, cy = cell ~/ columns;
      for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final nx = cx + dx, ny = cy + dy;
        if (nx < 0 || nx >= columns || ny < 0 || ny >= rows) continue;
        final next = ny * columns + nx;
        if (visited[next] || !clear(40 + nx * 4.0, 40 + ny * 4.0)) continue;
        visited[next] = true;
        queue.add(next);
      }
    }
    bool reachable(double x, double y) {
      final cx = ((x - 40) / 4).round(), cy = ((y - 40) / 4).round();
      return cx >= 0 &&
          cx < columns &&
          cy >= 0 &&
          cy < rows &&
          visited[cy * columns + cx];
    }

    final candidates = starsFor(board, spiders)
      ..sort((a, b) => (a.y - 280).abs().compareTo((b.y - 280).abs()));
    for (final c in candidates) {
      if (reachable(c.x, c.y) && clear(c.x, c.y, pickup: true))
        return LevelStar(c.x, c.y);
    }
    // Dense layouts can lack a safe coin candidate. Search reachable grid cells.
    final cells = [...queue]
      ..sort(
        (a, b) => (40 + (a ~/ columns) * 4 - 280).abs().compareTo(
          (40 + (b ~/ columns) * 4 - 280).abs(),
        ),
      );
    for (final cell in cells) {
      final x = 40 + (cell % columns) * 4.0, y = 40 + (cell ~/ columns) * 4.0;
      if (x >= 44 &&
          x <= 316 &&
          y >= 100 &&
          y <= 440 &&
          clear(x, y, pickup: true)) {
        return LevelStar(x, y);
      }
    }
    throw StateError(
      'Classic board has no reachable collectible star position.',
    );
  }

  static String finaleRule(int level) => definition(level).finaleRule;

  /// Check connected space around all targets before accepting a territory.
  static bool hasSafeRoutes(List<Hole> board, List<BoardSpider> spiders) {
    const columns = 51, rows = 82;
    final visited = List<bool>.filled(columns * rows, false);
    final queue = <int>[80 * columns + 25];
    visited[queue.first] = true;
    for (var head = 0; head < queue.length; head++) {
      final cell = queue[head], cx = cell % columns, cy = cell ~/ columns;
      for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final nx = cx + dx, ny = cy + dy;
        if (nx < 0 || nx >= columns || ny < 0 || ny >= rows) continue;
        final next = ny * columns + nx;
        if (visited[next]) continue;
        final x = 30 + nx * 6.0, y = 36 + ny * 6.0;
        if (board.any(
              (h) =>
                  math.pow(h.homeX - x, 2) + math.pow(h.homeY - y, 2) <
                  math.pow(14 + h.passReach, 2),
            ) ||
            spiders.any(
              (s) =>
                  math.pow(s.homeX - x, 2) + math.pow(s.homeY - y, 2) <
                  math.pow(s.zoneRadius + 10, 2),
            ))
          continue;
        visited[next] = true;
        queue.add(next);
      }
    }
    return board
        .where((h) => h.target > 0)
        .every(
          (h) => queue.any(
            (cell) =>
                math.pow(30 + (cell % columns) * 6 - h.homeX, 2) +
                    math.pow(36 + (cell ~/ columns) * 6 - h.homeY, 2) <
                math.pow(22 + math.max(0, h.passReach), 2),
          ),
        );
  }
}
