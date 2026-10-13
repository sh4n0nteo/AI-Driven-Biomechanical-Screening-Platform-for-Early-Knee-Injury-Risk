/// LESS checklist: the 17 items, their metadata and automated scoring.
///
/// The LESS is normally scored by a trained rater from video. These rules
/// score each item with a threshold on a measured feature. Every threshold,
/// band and tag comes from shared/less_rules.json through [LessRules].
library;

import 'features.dart';
import 'kinematics.dart';
import 'landing_events.dart';
import 'less_rules.dart';
import 'screening_config.dart';

enum LessGroup { initialContact, peakFlexion, overall }

/// The plane an item needs. Sagittal items need the side camera.
enum LessPlane { frontal, sagittal, both }

/// The 17 LESS items in published order (Padua et al., 2015, Table 1).
enum LessItem {
  kneeFlexionIc(1, LessGroup.initialContact, LessPlane.sagittal),
  hipFlexionIc(2, LessGroup.initialContact, LessPlane.sagittal),
  trunkFlexionIc(3, LessGroup.initialContact, LessPlane.sagittal),
  anklePlantarFlexionIc(4, LessGroup.initialContact, LessPlane.sagittal),
  kneeValgusIc(5, LessGroup.initialContact, LessPlane.frontal),
  lateralTrunkFlexionIc(6, LessGroup.initialContact, LessPlane.frontal),
  stanceWidthWide(7, LessGroup.initialContact, LessPlane.frontal),
  stanceWidthNarrow(8, LessGroup.initialContact, LessPlane.frontal),
  footPositionToeOut(9, LessGroup.initialContact, LessPlane.frontal),
  footPositionToeIn(10, LessGroup.initialContact, LessPlane.frontal),
  symmetricFootContact(11, LessGroup.initialContact, LessPlane.frontal),
  kneeFlexionDisplacement(12, LessGroup.peakFlexion, LessPlane.sagittal),
  hipFlexionAtPeak(13, LessGroup.peakFlexion, LessPlane.sagittal),
  trunkFlexionAtPeak(14, LessGroup.peakFlexion, LessPlane.sagittal),
  kneeValgusDisplacement(15, LessGroup.peakFlexion, LessPlane.frontal),
  jointDisplacement(16, LessGroup.overall, LessPlane.sagittal),
  overallImpression(17, LessGroup.overall, LessPlane.both);

  const LessItem(this.number, this.group, this.plane);

  final int number;
  final LessGroup group;
  final LessPlane plane;
}

extension LessItemRules on LessItem {
  LessItemSpec get spec => LessRules.current.items[this]!;

  /// Highest error points this item can add (1, or 2 for items 16 and 17).
  int get maxPoints => spec.maxPoints;

  /// How the rule relates to the published item.
  LessItemSource get source => spec.tag;

  List<RuleThreshold> get thresholds => spec.thresholds.values.toList();

  /// The publication behind a published rule.
  LessCitation? get citation => source == LessItemSource.published ? thresholds.first.citation : null;
}

enum LessItemState { flagged, notFlagged, notMeasurable }

class LessItemResult {
  const LessItemResult({
    required this.item,
    required this.state,
    required this.points,
    this.basis = MeasurementBasis.measured,
    this.frame,
    this.evidence,
  });

  final LessItem item;
  final LessItemState state;

  /// Error points (0..item.maxPoints). Zero when not measurable.
  final int points;
  final MeasurementBasis basis;

  /// Frame the item is judged at; the player jumps here.
  final int? frame;

  /// The feature value behind the decision, when there is one.
  final FeatureValue? evidence;
}

class LessResult {
  const LessResult(this.items);

  final List<LessItemResult> items;

  /// LESS score: total error points over measurable items (0..19).
  int get score => items.fold(0, (sum, r) => sum + r.points);

  bool get flagged => lessScoreIsFlagged(score);

  int get measurableCount => items.where((r) => r.state != LessItemState.notMeasurable).length;

  bool get isPartial => measurableCount < lessItemCount;

  LessItemResult of(LessItem item) => items.firstWhere((r) => r.item == item);
}

/// Scores all 17 items from the features. Items whose features are missing
/// (sagittal items in single-view capture) come back not measurable.
LessResult scoreLess(FeatureVector fv, LandingEvents events) {
  final ic = events.icFrame;
  final peak = events.kfmaxFrame;

  LessItemResult rule(LessItem item, FeatureValue? evidence, bool Function(double) isError, int frame) {
    if (evidence == null) {
      return LessItemResult(item: item, state: LessItemState.notMeasurable, points: 0, frame: frame);
    }
    final error = isError(evidence.value);
    return LessItemResult(
      item: item,
      state: error ? LessItemState.flagged : LessItemState.notFlagged,
      points: error ? 1 : 0,
      basis: evidence.basis,
      frame: frame,
      evidence: evidence,
    );
  }

  FeatureValue? worst(double? value, FeatureId source) {
    final basis = fv[source]?.basis;
    return value == null || basis == null ? null : FeatureValue(value, basis);
  }

  double? minOf(FeatureId a, FeatureId b) {
    final x = fv.value(a);
    final y = fv.value(b);
    return x == null || y == null ? null : (x < y ? x : y);
  }

  double? maxOf(FeatureId a, FeatureId b) {
    final x = fv.value(a);
    final y = fv.value(b);
    return x == null || y == null ? null : (x > y ? x : y);
  }

  final footAngle = minOf(FeatureId.footAngleIcLeft, FeatureId.footAngleIcRight);
  final toeIn = minOf(FeatureId.footProgressionLeft, FeatureId.footProgressionRight);
  final toeOut = maxOf(FeatureId.footProgressionLeft, FeatureId.footProgressionRight);

  final items = <LessItemResult>[
    rule(
      LessItem.kneeFlexionIc,
      worst(fv.kneeFlexionIcWorst, FeatureId.kneeFlexionIcLeft),
      (x) => x < LessRules.kneeFlexionIcMinDeg.value,
      ic,
    ),
    rule(
      LessItem.hipFlexionIc,
      fv[FeatureId.hipFlexionIc],
      (x) => x < LessRules.hipFlexionIcMinDeg.value,
      ic,
    ),
    rule(
      LessItem.trunkFlexionIc,
      fv[FeatureId.trunkFlexionIc],
      (x) => x < LessRules.trunkFlexionIcMinDeg.value,
      ic,
    ),
    rule(
      LessItem.anklePlantarFlexionIc,
      footAngle == null ? null : FeatureValue(footAngle, MeasurementBasis.measured),
      (x) => x < LessRules.footAngleIcMinDeg.value,
      ic,
    ),
    rule(
      LessItem.kneeValgusIc,
      worst(fv.fppaIcWorst, FeatureId.fppaIcLeft),
      (x) => x > LessRules.fppaIcMaxDeg.value,
      ic,
    ),
    rule(
      LessItem.lateralTrunkFlexionIc,
      fv[FeatureId.trunkLateralIc],
      (x) => x > LessRules.trunkLateralIcMaxDeg.value,
      ic,
    ),
    rule(
      LessItem.stanceWidthWide,
      fv[FeatureId.stanceWidthIc],
      (x) => x > LessRules.stanceWideMaxRatio.value,
      ic,
    ),
    rule(
      LessItem.stanceWidthNarrow,
      fv[FeatureId.stanceWidthIc],
      (x) => x < LessRules.stanceNarrowMinRatio.value,
      ic,
    ),
    rule(
      LessItem.footPositionToeOut,
      toeOut == null ? null : FeatureValue(toeOut, MeasurementBasis.measured),
      (x) => x > LessRules.toeOutMaxDeg.value,
      ic,
    ),
    rule(
      LessItem.footPositionToeIn,
      toeIn == null ? null : FeatureValue(toeIn, MeasurementBasis.measured),
      // Foot progression is negative when the toes point in.
      (x) => -x > LessRules.toeInMaxDeg.value,
      ic,
    ),
    rule(
      LessItem.symmetricFootContact,
      fv[FeatureId.contactOffset],
      (x) => x > LessRules.contactOffsetMaxMs.value,
      ic,
    ),
    rule(
      LessItem.kneeFlexionDisplacement,
      fv[FeatureId.kneeFlexionDisplacement],
      (x) => x < LessRules.kneeFlexionDisplacementMinDeg.value,
      peak,
    ),
    rule(
      LessItem.hipFlexionAtPeak,
      fv[FeatureId.hipFlexionAtPeak],
      (x) => x < LessRules.hipFlexionAtPeakMinDeg.value,
      peak,
    ),
    rule(
      LessItem.trunkFlexionAtPeak,
      fv[FeatureId.trunkFlexionAtPeak],
      (x) => x < LessRules.trunkFlexionAtPeakMinDeg.value,
      peak,
    ),
    rule(
      LessItem.kneeValgusDisplacement,
      fv[FeatureId.valgusDisplacement],
      (x) => x > LessRules.valgusDisplacementMaxDeg.value,
      peak,
    ),
  ];

  // Item 16, joint displacement (soft 0 / average 1 / stiff 2). LESS judges
  // sagittal motion of the trunk, hips and knees together, so the rule sums
  // their displacement from initial contact to peak knee flexion.
  FeatureValue? displacement(FeatureId atPeak, FeatureId atIc) {
    final a = fv[atPeak];
    final b = fv[atIc];
    return a == null || b == null ? null : FeatureValue(a.value - b.value, _weaker(a.basis, b.basis));
  }

  final parts = [
    displacement(FeatureId.trunkFlexionAtPeak, FeatureId.trunkFlexionIc),
    displacement(FeatureId.hipFlexionAtPeak, FeatureId.hipFlexionIc),
    fv[FeatureId.kneeFlexionDisplacement],
  ];
  if (parts.contains(null)) {
    items.add(
      LessItemResult(
        item: LessItem.jointDisplacement,
        state: LessItemState.notMeasurable,
        points: 0,
        frame: peak,
      ),
    );
  } else {
    final sum = parts.fold(0.0, (total, p) => total + p!.value);
    final basis = parts.map((p) => p!.basis).reduce(_weaker);
    final jointPoints = sum >= LessRules.jointSoftMinSumDeg.value
        ? 0
        : sum < LessRules.jointStiffBelowSumDeg.value
        ? 2
        : 1;
    items.add(
      LessItemResult(
        item: LessItem.jointDisplacement,
        state: jointPoints > 0 ? LessItemState.flagged : LessItemState.notFlagged,
        points: jointPoints,
        basis: basis,
        frame: peak,
        evidence: FeatureValue(sum, basis),
      ),
    );
  }

  // Item 17, overall impression (excellent 0 / average 1 / poor 2). A
  // rater's holistic judgement; approximated from how many of items 1-16 are
  // flagged. With items missing in this view the count is a lower bound, so
  // the item is marked estimated.
  final scored = items.where((r) => r.state != LessItemState.notMeasurable).toList();
  final flags = scored.where((r) => r.state == LessItemState.flagged).length;
  final overall = flags >= LessRules.overallPoorMinFlags.value
      ? 2
      : flags >= LessRules.overallAverageMinFlags.value
      ? 1
      : 0;
  final overallBasis =
      scored.length < items.length || scored.any((r) => r.basis == MeasurementBasis.estimated)
      ? MeasurementBasis.estimated
      : MeasurementBasis.measured;
  items.add(
    LessItemResult(
      item: LessItem.overallImpression,
      state: overall > 0 ? LessItemState.flagged : LessItemState.notFlagged,
      points: overall,
      basis: overallBasis,
      frame: peak,
      evidence: FeatureValue(flags.toDouble(), overallBasis),
    ),
  );

  assert(items.length == lessItemCount);
  return LessResult(items);
}

MeasurementBasis _weaker(MeasurementBasis a, MeasurementBasis b) =>
    a == MeasurementBasis.estimated || b == MeasurementBasis.estimated ? MeasurementBasis.estimated : a;
