import 'classic_levels.dart';
import 'classic_obstacles.dart';
import 'game.dart' show Hole;

/// A single holiday edition. The exclusive end keeps every event surface on
/// the same schedule, including when the app remains open across midnight.
abstract final class WinterEvent {
  static const id = 'winter_arcade_2026';
  static final startsAt = DateTime.utc(2026, 12, 14);
  static final endsAt = DateTime.utc(2027, 1, 8);
  static bool activeAt(DateTime date) =>
      !date.toUtc().isBefore(startsAt) && date.toUtc().isBefore(endsAt);
}

abstract final class WinterChallenge {
  static const title = 'Starry Ascent';
  static const level = ClassicLevelDefinition(
    name: title,
    holes: [
      Hole(88, 430, target: 1),
      Hole(272, 430, target: 2),
      Hole(116, 350, target: 3),
      Hole(244, 350, target: 4),
      Hole(140, 270, target: 5),
      Hole(220, 270, target: 6),
      Hole(154, 195, target: 7),
      Hole(206, 195, target: 8),
      Hole(180, 125, target: 9),
      Hole(180, 65, target: 10),
      Hole(62, 100),
      Hole(298, 100),
      Hole(78, 190),
      Hole(282, 190),
      Hole(88, 270),
      Hole(272, 270),
      Hole(65, 350),
      Hole(295, 350),
      Hole(48, 407),
      Hole(312, 407),
      Hole(112, 120),
      Hole(248, 120),
    ],
    bumpers: [
      ClassicBumper(180, 380, radius: 16, kick: 65),
      ClassicBumper(180, 232, radius: 12, kick: 60),
    ],
    gates: [
      ClassicGate(
        180,
        305,
        length: 106,
        period: 6.6,
        openSeconds: 4.4,
        phase: 0,
      ),
      ClassicGate(
        180,
        158,
        length: 86,
        period: 7.2,
        openSeconds: 4.6,
        phase: 3.6,
      ),
    ],
  );
}
