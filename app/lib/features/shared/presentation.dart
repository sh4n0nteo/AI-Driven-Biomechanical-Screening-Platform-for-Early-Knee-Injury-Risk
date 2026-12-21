/// Maps domain values onto design-system vocabulary and formats numbers.
/// Keeps components free of domain types and screens free of formatting.
library;

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../../pipeline/model/labels.dart' show featureUnits;
import '../../pipeline/real_pipeline.dart' show RealPipelineAssets;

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

String stateBody(ScoreEstimate s) => switch (s.state) {
  ScoreState.aboveCutoff => S.stateAboveBody,
  ScoreState.belowCutoff => S.stateBelowBody,
  ScoreState.inconclusive => S.stateInconclusiveBody(
    points(s.estimate!),
    points(s.lower!),
    points(s.upper!),
    s.cutoff,
  ),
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

/// A landmark below this visibility is treated as missing: the gate the
/// pipeline applied (VISIBILITY_GATE, shared/pipeline_config.json).
double get landmarkConfidenceGate => RealPipelineAssets.current.pipeline.visibilityGate;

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

/// What an attribution's bar says: the model column's label.
String attributionSentence(Attribution a) => S.featureColumnLabels[a.column]!;

/// The measured value next to the bar, and its unit (feature_dictionary.csv's
/// unit, as separate strings for MeasureText).
(String, String) attributionValue(Attribution a) {
  final v = a.observed;
  if (v == null) return (S.notMeasuredShort, '');
  return switch (featureUnits[a.column]!) {
    'deg' => (v.toStringAsFixed(1), S.unitDegrees),
    'shoulder widths' => (v.toStringAsFixed(2), S.unitShoulderWidth),
    'hip widths' => (v.toStringAsFixed(2), S.unitHipWidth),
    'ms' => (v.round().toString(), S.unitMs),
    'ratio' => (v.toStringAsFixed(2), ''),
    'points' => (v.round().toString(), S.unitPoints),
    'count' => (v.round().toString(), ''),
    final unit => throw StateError('unknown unit $unit for ${a.column}'),
  };
}

/// Frame the player jumps to for an attribution: the frame its input is read
/// at, else initial contact.
int attributionFrame(Attribution a, LandingEvents e) => a.frame ?? e.icFrame;

/// What the results screen and the report say about an unassessable run: the
/// last reason recorded wins, as on screen.
typedef FailureCopy = ({QualityReasonCode reason, String title, String body, List<String> tips});

FailureCopy failureCopyOf(QualityReport q) {
  final reason = q.reasons.lastOrNull ?? QualityReasonCode.lowLandmarkConfidence;
  final (title, body, tips) = switch (reason) {
    QualityReasonCode.lowLandmarkConfidence => (S.failQualityTitle, S.failQualityBody, S.failQualityTips),
    QualityReasonCode.landingNotDetected => (S.failLandingTitle, S.failLandingBody, S.failLandingTips),
    QualityReasonCode.videoUnreadable => (S.failVideoTitle, S.failVideoBody, S.failVideoTips),
    QualityReasonCode.decodeFailed => (S.failDecodeTitle, S.failDecodeBody, S.failDecodeTips),
    QualityReasonCode.noPose => (S.failNoPoseTitle, S.failNoPoseBody, S.failNoPoseTips),
    QualityReasonCode.syncUnresolved => (
      S.failSyncTitle,
      q.code == 'LANDING_SYNC_NO_OVERLAP' ? S.failSyncOverlapBody : S.failSyncBody,
      S.failSyncTips,
    ),
    QualityReasonCode.degenerateGeometry => (S.failGeometryTitle, S.failGeometryBody, S.failGeometryTips),
  };
  return (reason: reason, title: title, body: body, tips: tips);
}
