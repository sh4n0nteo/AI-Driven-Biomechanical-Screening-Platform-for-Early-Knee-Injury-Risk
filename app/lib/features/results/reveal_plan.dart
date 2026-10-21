import 'dart:math' as math;

import '../../design_system/design_system.dart';

/// The results reveal, in one place (D-033): the score first, then the
/// evidence. Every start is a slice of the screen's one Reveal clock, and
/// everything lands within [Motion.revealCap] (Reveal asserts it).
///
///   score card 0 · player 70 · drivers 140 · checklist 210 · curves 280 ·
///   quality 350 ms; inside them: the count, range and state (score card),
///   bars from 390 ms 80 ms apart, rows from 350 ms 70 ms apart, curves drawn
///   from 530 ms.
abstract final class RevealPlan {
  /// Cards in reading order: 0 score, 1 player, 2 drivers, 3 checklist,
  /// 4 curves, 5 quality.
  static Duration card(int slot) => Motion.stagger * slot;

  /// The [rank]-th driver bar (0-based) grows out from zero once its card has
  /// entered. Only the first five are shown at first; later ones (after
  /// "Show all") are at rest.
  static Duration driverBar(int rank) => card(2) + Motion.base + Motion.barStep * math.min(rank, 4);

  /// The [index]-th checklist row in reading order (0-based) enters as the
  /// card finishes rising.
  static Duration lessRow(int index) => card(3) + Motion.stagger * 2 + Motion.stagger * index;

  /// A flagged row's one-time sweep, after the row has entered.
  static Duration lessSweep(int index) => lessRow(index) + Motion.fast;

  /// The curves draw on once their card has entered.
  static final Duration curvesDraw = card(4) + Motion.base;
}
