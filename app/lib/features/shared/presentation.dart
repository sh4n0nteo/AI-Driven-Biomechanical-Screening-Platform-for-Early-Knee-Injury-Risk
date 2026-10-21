/// Maps domain values onto design-system vocabulary and formats numbers.
/// Keeps components free of domain types and screens free of formatting.
library;

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../../pipeline/model/labels.dart' show featureUnits;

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

/// [stateBody] for this result: a one-foot landing (D-033) is checklist only for its own reason.
String stateBodyFor(ScreeningResult r) =>
    r.oneFootLanding != null && r.state == ScoreState.checklistOnly ? S.stateOneFootBody : stateBody(r.state);

/// What a checklist row says: its state, or why it wasn't assessed (D-033), with the leg it
/// was scored from.
String lessRowWords(LessItemResult r) {
  final words = switch (r.state) {
    LessItemState.flagged => S.lessFlagged,
    LessItemState.notFlagged => S.lessNotFlagged,
    LessItemState.notMeasurable => r.needsBothFeet ? S.lessNeedsBothFeet : S.lessNotMeasurable,
  };
  return r.leg == null ? words : '$words (${S.lessLegOnly(r.leg!).toLowerCase()})';
}

/// The checklist's flagged item numbers, for where no total may be shown (D-033).
List<int> flaggedNumbers(LessResult less) => [
  for (final r in less.items)
    if (r.state == LessItemState.flagged) r.item.number,
];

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

/// The joints a LESS item is judged on, ringed on the skeleton when the item
/// is hovered or selected. Display only: which joints to point at, not how
/// the item is scored (that is the rule file's job).
Set<PoseLandmark> jointsOf(LessItem item) => switch (item) {
  LessItem.kneeFlexionIc ||
  LessItem.medialKneePositionIc ||
  LessItem.kneeFlexionDisplacement ||
  LessItem.medialKneeDisplacement => const {PoseLandmark.leftKnee, PoseLandmark.rightKnee},
  LessItem.hipFlexionIc ||
  LessItem.hipFlexionDisplacement => const {PoseLandmark.leftHip, PoseLandmark.rightHip},
  LessItem.trunkFlexionIc || LessItem.lateralTrunkFlexionIc || LessItem.trunkFlexionDisplacement => const {
    PoseLandmark.leftShoulder,
    PoseLandmark.rightShoulder,
    PoseLandmark.leftHip,
    PoseLandmark.rightHip,
  },
  LessItem.anklePlantarFlexionIc ||
  LessItem.stanceWidthWide ||
  LessItem.stanceWidthNarrow ||
  LessItem.footPositionToeOut ||
  LessItem.footPositionToeIn ||
  LessItem.symmetricFootContact => const {
    PoseLandmark.leftAnkle,
    PoseLandmark.rightAnkle,
    PoseLandmark.leftFootIndex,
    PoseLandmark.rightFootIndex,
  },
  LessItem.jointDisplacement || LessItem.overallImpression => const {
    PoseLandmark.leftHip,
    PoseLandmark.rightHip,
    PoseLandmark.leftKnee,
    PoseLandmark.rightKnee,
    PoseLandmark.leftAnkle,
    PoseLandmark.rightAnkle,
  },
};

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
  FeatureUnit.ratio => (value.toStringAsFixed(2), ''),
  FeatureUnit.points => (value.round().toString(), S.unitPoints),
  FeatureUnit.count => (value.round().toString(), ''),
};

/// A NaN (a frame or leg the pipeline could not measure) shows as a dash.
String degrees(double v) => v.isFinite ? '${v.toStringAsFixed(1)}${S.unitDegrees}' : S.noValue;

String seconds(int ms) => (ms / 1000).toStringAsFixed(1);

String _two(int v) => v.toString().padLeft(2, '0');

/// 2026-10-13 14:05, in the browser's local time.
String dateTime(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}';

String clockTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

String trialLabel(ScreeningResult r) =>
    r.input.isDemo ? S.demoTrialName(r.input.demoTrialId!) : (r.input.frontal?.name ?? S.uploadedTrial);

/// What an attribution's bar says: the demo model's observation sentence, or
/// the shipped model's column label (S.featureColumnLabels).
String attributionSentence(Attribution a) => a.feature != null
    ? S.driverSentence(a.feature!, raisesEstimate: a.value > 0)
    : S.featureColumnLabels[a.column]!;

/// The measured value next to the bar, formatted with its unit.
(String, String) attributionValue(Attribution a) {
  final v = a.observed;
  if (v == null) return (S.notMeasuredShort, '');
  return formatFeature(v, a.feature?.unit ?? _columnUnit[featureUnits[a.column]]!);
}

/// feature_dictionary.csv unit -> display unit.
const _columnUnit = {
  'deg': FeatureUnit.degrees,
  'ms': FeatureUnit.milliseconds,
  'hip widths': FeatureUnit.hipWidths,
  'shoulder widths': FeatureUnit.shoulderWidths,
  'ratio': FeatureUnit.ratio,
  'points': FeatureUnit.points,
  'count': FeatureUnit.count,
};

/// Frame the player jumps to for an attribution; null when there is no frame
/// to show (see [frameForFeature]).
int? attributionFrame(Attribution a, LandingEvents e) =>
    a.feature != null ? frameForFeature(a.feature!, e) : (a.frame ?? e.icFrame);

/// Frame a feature is judged at (for "show in player").
///
/// A per-leg feature needs that leg's events. With trial-level events
/// ([LandingEvents.trial]) there are none, and jumping to the trial frame could
/// show the other leg's contact (D-027 4: nothing approximated), so the result
/// is null and the row offers no jump. A plain check, not an assert, so it
/// holds in profile and release builds too.
int? frameForFeature(FeatureId id, LandingEvents e) => switch (id) {
  FeatureId.kneeFlexionIcLeft ||
  FeatureId.fppaIcLeft ||
  FeatureId.footAngleIcLeft => e.hasSides ? e.left.icFrame : null,
  FeatureId.kneeFlexionIcRight ||
  FeatureId.fppaIcRight ||
  FeatureId.footAngleIcRight => e.hasSides ? e.right.icFrame : null,
  FeatureId.kneeFlexionPeakLeft || FeatureId.fppaPeakLeft => e.hasSides ? e.left.kfmaxFrame : null,
  FeatureId.kneeFlexionPeakRight || FeatureId.fppaPeakRight => e.hasSides ? e.right.kfmaxFrame : null,
  FeatureId.kneeFlexionDisplacement ||
  FeatureId.valgusDisplacement ||
  FeatureId.kneeMedialOffsetMax ||
  FeatureId.hipFlexionAtPeak ||
  FeatureId.trunkFlexionAtPeak => e.kfmaxFrame,
  _ => e.icFrame,
};
