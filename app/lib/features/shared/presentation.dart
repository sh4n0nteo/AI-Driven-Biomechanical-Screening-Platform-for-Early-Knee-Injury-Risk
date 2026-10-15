/// Maps domain values onto design-system vocabulary and formats numbers.
/// Keeps components free of domain types and screens free of formatting.
library;

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';

RiskTone toneOf(ScoreState s) => switch (s) {
  ScoreState.aboveCutoff => RiskTone.elevated,
  ScoreState.belowCutoff => RiskTone.typical,
  ScoreState.inconclusive => RiskTone.inconclusive,
  ScoreState.checklistOnly => RiskTone.checklistOnly,
  ScoreState.unableToAssess => RiskTone.insufficient,
};

String stateLabel(ScoreState s) => switch (s) {
  ScoreState.aboveCutoff => S.stateAbove,
  ScoreState.belowCutoff => S.stateBelow,
  ScoreState.inconclusive => S.stateInconclusive,
  ScoreState.checklistOnly => S.stateChecklistOnly,
  ScoreState.unableToAssess => S.verdictInsufficient,
};

String stateBody(ScoreState s) => switch (s) {
  ScoreState.aboveCutoff => S.stateAboveBody,
  ScoreState.belowCutoff => S.stateBelowBody,
  ScoreState.inconclusive => S.stateInconclusiveBody,
  ScoreState.checklistOnly => S.stateChecklistOnlyBody(ModelEval.current),
  ScoreState.unableToAssess => S.verdictInsufficientBody,
};

/// A score on the LESS scale, one decimal.
String points(double v) => v.toStringAsFixed(1);

/// "3.2 (range 0.8 to 5.7)": the estimate is never shown without its range.
String scoreText(ScoreEstimate s) => S.scoreLine(points(s.estimate!), points(s.lower!), points(s.upper!));

/// The video checklist's bias on test data for this run's capture setup and
/// pose delegate (each delegate's checklist was evaluated on its own landmarks).
double checklistBiasFor(ScreeningResult r) => ModelEval.current.checklistBiasFor(
  r.provenance.delegate.delegate,
  twoView: r.config == CaptureConfig.twoView,
);

LessRowState rowStateOf(LessItemState s) => switch (s) {
  LessItemState.flagged => LessRowState.flagged,
  LessItemState.notFlagged => LessRowState.notFlagged,
  LessItemState.notMeasurable => LessRowState.notMeasurable,
};

/// Value and unit as separate strings, for MeasureText.
(String, String) formatFeature(double value, FeatureUnit unit) => switch (unit) {
  FeatureUnit.degrees => (value.toStringAsFixed(1), S.unitDegrees),
  FeatureUnit.shoulderWidths => (value.toStringAsFixed(2), S.unitShoulderWidth),
  FeatureUnit.hipWidths => (value.toStringAsFixed(2), S.unitHipWidth),
  FeatureUnit.milliseconds => (value.round().toString(), S.unitMs),
};

String degrees(double v) => '${v.toStringAsFixed(1)}${S.unitDegrees}';

String seconds(int ms) => (ms / 1000).toStringAsFixed(1);

String _two(int v) => v.toString().padLeft(2, '0');

/// 2026-10-13 14:05, in the browser's local time.
String dateTime(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}';

String clockTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

String trialLabel(ScreeningResult r) =>
    r.input.isDemo ? S.demoTrialName(r.input.demoTrialId!) : (r.input.frontal?.name ?? S.uploadedTrial);

/// Frame a feature is judged at (for "show in player").
int frameForFeature(FeatureId id, LandingEvents e) => switch (id) {
  FeatureId.kneeFlexionIcLeft || FeatureId.fppaIcLeft || FeatureId.footAngleIcLeft => e.left.icFrame,
  FeatureId.kneeFlexionIcRight || FeatureId.fppaIcRight || FeatureId.footAngleIcRight => e.right.icFrame,
  FeatureId.kneeFlexionPeakLeft || FeatureId.fppaPeakLeft => e.left.kfmaxFrame,
  FeatureId.kneeFlexionPeakRight || FeatureId.fppaPeakRight => e.right.kfmaxFrame,
  FeatureId.kneeFlexionDisplacement ||
  FeatureId.valgusDisplacement ||
  FeatureId.kneeMedialOffsetMax ||
  FeatureId.hipFlexionAtPeak ||
  FeatureId.trunkFlexionAtPeak => e.kfmaxFrame,
  _ => e.icFrame,
};
