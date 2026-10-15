/// M5: the estimated mocap-rule LESS score and its range (D-018).
library;

import 'model_eval.dart';

/// What the screen says about one trial. Never a statement about injury.
enum ScoreState {
  /// The whole range is below the cut-off.
  belowCutoff,

  /// The range contains the cut-off.
  inconclusive,

  /// The whole range is at or above the cut-off.
  aboveCutoff,

  /// Single-view capture: the model carries no information here (D-018; the
  /// evaluation's single-view numbers are in ModelEval), so only the video
  /// checklist is shown.
  checklistOnly,

  /// The quality gate or landing detection failed.
  unableToAssess,
}

/// An estimated mocap-rule LESS total with the range the reference value is
/// expected to lie in, on the 0..max LESS scale.
class ScoreEstimate {
  const ScoreEstimate._({
    required this.state,
    required this.cutoff,
    this.estimate,
    this.lower,
    this.upper,
    this.rawEstimate,
  });

  const ScoreEstimate.checklistOnly({required int cutoff})
    : this._(state: ScoreState.checklistOnly, cutoff: cutoff);

  const ScoreEstimate.unableToAssess({required int cutoff})
    : this._(state: ScoreState.unableToAssess, cutoff: cutoff);

  final ScoreState state;
  final int cutoff;

  /// Estimate clipped to 0..max; null when no estimate is shown.
  final double? estimate;
  final double? lower;
  final double? upper;

  /// The model output before clipping (what the attributions sum to).
  final double? rawEstimate;

  bool get hasEstimate => estimate != null;
}

/// The range and state for a model output [raw].
///
/// [limits] are Bland–Altman limits of (estimate − reference), so the
/// reference value lies in [estimate − upper, estimate − lower]: an estimate
/// that tends to run low (negative bias) gets a range that reaches higher.
/// The estimate and both ends are clipped to [0, maxScore]. Clipping never
/// moves a value across the cut-off, so it never changes the state.
ScoreEstimate scoreEstimateFor(
  double raw, {
  required AgreementLimits limits,
  required int cutoff,
  required int maxScore,
}) {
  double clip(double v) => v.clamp(0, maxScore).toDouble();
  final estimate = clip(raw);
  final lower = clip(estimate - limits.upper);
  final upper = clip(estimate - limits.lower);
  final state = upper < cutoff
      ? ScoreState.belowCutoff
      : lower >= cutoff
      ? ScoreState.aboveCutoff
      : ScoreState.inconclusive;
  return ScoreEstimate._(
    state: state,
    cutoff: cutoff,
    estimate: estimate,
    lower: lower,
    upper: upper,
    rawEstimate: raw,
  );
}
