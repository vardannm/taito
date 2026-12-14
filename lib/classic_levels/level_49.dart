part of '../classic_levels.dart';

// Classic level 49. Coordinates use the 360 x 560 board.
const classicLevel49 = ClassicLevelDefinition(
  name: "Widow gallery",
  holes: [
    Hole(120, 440, target: 1),
    Hole(234, 350, target: 2),
    Hole(126, 220, target: 3),
    Hole(234, 445, target: 4),
    Hole(126, 350, target: 5),
    Hole(234, 150, target: 6),
    Hole(100, 60, target: 7),
    Hole(234, 285, target: 8),
    Hole(126, 90, target: 9),
    Hole(270, 50, target: 10),
    Hole(
      72,
      120,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 0),
    ),
    Hole(
      72,
      185,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 0),
    ),
    Hole(
      72,
      250,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 0),
    ),
    Hole(
      72,
      315,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 0),
    ),
    Hole(
      72,
      380,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 0),
    ),
    Hole(
      180,
      120,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 2.094),
    ),
    Hole(
      180,
      185,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 2.094),
    ),
    Hole(
      180,
      250,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 2.094),
    ),
    Hole(
      180,
      315,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 2.094),
    ),
    Hole(
      180,
      380,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 2.094),
    ),
    Hole(
      288,
      120,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 4.189),
    ),
    Hole(
      288,
      185,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 4.189),
    ),
    Hole(
      288,
      250,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 4.189),
    ),
    Hole(
      288,
      315,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 4.189),
    ),
    Hole(
      288,
      380,
      pulse: HolePulse(minSize: 0.5, maxSize: 2.1, period: 3.3, phase: 4.189),
    ),
    Hole(98, 410),
    Hole(148, 410),
    Hole(248, 410),
    Hole(73, 453.3),
    Hole(273, 453.3),
  ],
  spiders: [
    ClassicSpiderPlacement(
      x: 126,
      y: 285,
      zoneRadius: 16,
      phase: 0,
      chaseSpeed: 86,
      bodyRadius: 6,
    ),
    ClassicSpiderPlacement(
      x: 234,
      y: 218,
      zoneRadius: 16,
      phase: 2,
      chaseSpeed: 86,
      bodyRadius: 6,
    ),
    ClassicSpiderPlacement(
      x: 180,
      y: 56,
      zoneRadius: 16,
      phase: 4,
      chaseSpeed: 86,
      bodyRadius: 6,
    ),
  ],
  finaleTitle: "Widow gallery",
  finaleRule:
      "Columns of holes breathe one after another. These spiders are the fastest yet.",
  hazards: [],
  firstHazardAfter: 3,
  hazardInterval: 9,
);
