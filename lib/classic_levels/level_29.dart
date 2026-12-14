part of '../classic_levels.dart';

// Classic level 29. Coordinates use the 360 x 560 board.
const classicLevel29 = ClassicLevelDefinition(
  name: "Final ascent",
  holes: [
    Hole(120, 445, target: 1),
    Hole(262, 346, target: 2),
    Hole(78, 238, target: 3),
    Hole(230, 346, target: 4),
    Hole(70, 130, target: 5),
    Hole(246, 238, target: 6),
    Hole(92, 46, target: 7),
    Hole(262, 130, target: 8),
    Hole(140, 230, target: 9),
    Hole(284, 46, target: 10),
    Hole(
      45,
      395,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 0),
    ),
    Hole(
      99,
      395,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 1.047),
    ),
    Hole(
      153,
      395,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 2.094),
    ),
    Hole(
      207,
      395,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 3.142),
    ),
    Hole(
      261,
      395,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 4.189),
    ),
    Hole(
      315,
      395,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 5.236),
    ),
    Hole(
      45,
      290,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 3.142),
    ),
    Hole(
      99,
      290,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 2.094),
    ),
    Hole(
      153,
      290,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 1.047),
    ),
    Hole(
      207,
      290,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 0),
    ),
    Hole(
      261,
      290,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: -1.047),
    ),
    Hole(
      315,
      290,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: -2.094),
    ),
    Hole(
      45,
      185,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 1.571),
    ),
    Hole(
      99,
      185,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 2.618),
    ),
    Hole(
      153,
      185,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 3.665),
    ),
    Hole(
      207,
      185,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 4.712),
    ),
    Hole(
      261,
      185,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 5.76),
    ),
    Hole(
      315,
      185,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 6.807),
    ),
    Hole(
      45,
      85,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: 0),
    ),
    Hole(
      99,
      85,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: -1.047),
    ),
    Hole(
      153,
      85,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: -2.094),
    ),
    Hole(
      207,
      85,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: -3.142),
    ),
    Hole(
      261,
      85,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: -4.189),
    ),
    Hole(
      315,
      85,
      pulse: HolePulse(minSize: 0.4, maxSize: 2.3, period: 3.6, phase: -5.236),
    ),
    Hole(180, 446),
    Hole(40, 446),
    Hole(320, 446),
    Hole(330, 340),
    Hole(30, 238),
    Hole(195, 238),
    Hole(330, 238),
    Hole(170, 130),
    Hole(330, 130),
    Hole(185, 40),
  ],
  spiders: [
    ClassicSpiderPlacement(
      x: 176,
      y: 342,
      zoneRadius: 24,
      phase: 0,
      chaseSpeed: 64,
      bodyRadius: 6,
    ),
  ],
  finaleTitle: "Rolling gates",
  finaleRule:
      "An opening runs along each row of holes. Follow it, then rise through.",
  hazards: [],
  firstHazardAfter: 3,
  hazardInterval: 9,
);
