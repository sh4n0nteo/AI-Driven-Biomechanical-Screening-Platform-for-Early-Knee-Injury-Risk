import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/shared/presentation.dart';
import 'package:acl_screening/l10n/strings.dart';

/// What a scored result must show, worked out here from the installed JSON
/// (D-018, D-020) rather than written in: the range is the estimate minus the
/// limits of the delegate the run used, clipped to the LESS scale, and the
/// state compares that range with the cut-off. Independent arithmetic, not a
/// call to scoreEstimateFor, so the tests check the pipeline. When the model
/// or its limits change, these expectations follow the JSON.
class ExpectedScore {
  ExpectedScore._(this.estimate, this.lower, this.upper, this.state);

  factory ExpectedScore.of(ScreeningResult r) =>
      ExpectedScore.at(r.score.estimate!, r.provenance.delegate.delegate);

  factory ExpectedScore.at(double estimate, PoseDelegate delegate) {
    final l = ModelEval.current.limitsFor(delegate);
    double clip(double v) => v < 0 ? 0 : (v > lessMaxScore ? lessMaxScore.toDouble() : v);
    final lower = clip(estimate - l.upper);
    final upper = clip(estimate - l.lower);
    final state = upper < lessThreshold
        ? ScoreState.belowCutoff
        : lower >= lessThreshold
        ? ScoreState.aboveCutoff
        : ScoreState.inconclusive;
    return ExpectedScore._(estimate, lower, upper, state);
  }

  final double estimate;
  final double lower;
  final double upper;
  final ScoreState state;

  String get line => S.scoreLine(points(estimate), points(lower), points(upper));
  String get scaleLabel => S.scoreScaleLabel(points(estimate), points(lower), points(upper), lessThreshold);
  String get stateText => stateLabel(state);
}
