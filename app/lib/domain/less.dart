/// LESS checklist: the 17 items, their metadata and automated scoring.
///
/// The LESS is normally scored by a trained rater from video. These rules
/// approximate each item with a threshold on a measured feature; the
/// thresholds in [LessRules] are provisional ("less-rules 0.1") and are
/// stated as such on the Methodology page.
library;

import 'features.dart';
import 'kinematics.dart';
import 'landing_events.dart';
import 'screening_config.dart';

enum LessGroup { initialContact, peakFlexion, overall }

/// The plane an item needs. Sagittal items need the side camera.
enum LessPlane { frontal, sagittal, both }

/// The 17 LESS items in published order.
enum LessItem {
  kneeFlexionIc(1, LessGroup.initialContact, LessPlane.sagittal),
  hipFlexionIc(2, LessGroup.initialContact, LessPlane.sagittal),
  trunkFlexionIc(3, LessGroup.initialContact, LessPlane.sagittal),
  anklePlantarFlexionIc(4, LessGroup.initialContact, LessPlane.sagittal),
  kneeValgusIc(5, LessGroup.initialContact, LessPlane.frontal),
  lateralTrunkFlexionIc(6, LessGroup.initialContact, LessPlane.frontal),
  stanceWidthWide(7, LessGroup.initialContact, LessPlane.frontal),
  stanceWidthNarrow(8, LessGroup.initialContact, LessPlane.frontal),
  footPositionToeIn(9, LessGroup.initialContact, LessPlane.frontal),
  footPositionToeOut(10, LessGroup.initialContact, LessPlane.frontal),
  symmetricFootContact(11, LessGroup.initialContact, LessPlane.frontal),
  kneeFlexionDisplacement(12, LessGroup.peakFlexion, LessPlane.sagittal),
  hipFlexionAtPeak(13, LessGroup.peakFlexion, LessPlane.sagittal),
  trunkFlexionAtPeak(14, LessGroup.peakFlexion, LessPlane.sagittal),
  kneeValgusDisplacement(15, LessGroup.peakFlexion, LessPlane.frontal),
  jointDisplacement(16, LessGroup.overall, LessPlane.sagittal, maxPoints: 2),
  overallImpression(17, LessGroup.overall, LessPlane.both, maxPoints: 2);

  const LessItem(this.number, this.group, this.plane, {this.maxPoints = 1});

  final int number;
  final LessGroup group;
  final LessPlane plane;
  final int maxPoints;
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

/// Provisional automated thresholds (less-rules 0.1).
abstract final class LessRules {
  static const double kneeFlexionIcMinDeg = 30;
  static const double hipFlexionIcMinDeg = 30;
  static const double trunkFlexionIcMinDeg = 10;
  static const double footAngleIcMinDeg = 5;
  static const double fppaIcMaxDeg = 8;
  static const double trunkLateralIcMaxDeg = 7;
  static const double stanceWideMaxRatio = 1.4;
  static const double stanceNarrowMinRatio = 0.9;
  static const double toeInMinDeg = -10;
  static const double toeOutMaxDeg = 30;
  static const double contactOffsetMaxMs = 20;
  static const double kneeFlexionDisplacementMinDeg = 45;
  static const double hipFlexionAtPeakMinDeg = 60;
  static const double trunkFlexionAtPeakMinDeg = 25;
  static const double valgusDisplacementMaxDeg = 6;

  /// Peak knee flexion at or above this is a soft landing (item 16 = 0).
  static const double softLandingMinDeg = 85;

  /// Peak knee flexion below this is a stiff landing (item 16 = 2).
  static const double stiffLandingMaxDeg = 60;

  /// Peak FPPA at or above this is large frontal-plane motion (item 17 = 2).
  static const double largeFrontalMotionDeg = 15;

  /// Peak FPPA below this counts as no frontal-plane motion (item 17 = 0).
  static const double noFrontalMotionDeg = 10;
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
      (x) => x < LessRules.kneeFlexionIcMinDeg,
      ic,
    ),
    rule(LessItem.hipFlexionIc, fv[FeatureId.hipFlexionIc], (x) => x < LessRules.hipFlexionIcMinDeg, ic),
    rule(
      LessItem.trunkFlexionIc,
      fv[FeatureId.trunkFlexionIc],
      (x) => x < LessRules.trunkFlexionIcMinDeg,
      ic,
    ),
    rule(
      LessItem.anklePlantarFlexionIc,
      footAngle == null ? null : FeatureValue(footAngle, MeasurementBasis.measured),
      (x) => x < LessRules.footAngleIcMinDeg,
      ic,
    ),
    rule(
      LessItem.kneeValgusIc,
      worst(fv.fppaIcWorst, FeatureId.fppaIcLeft),
      (x) => x > LessRules.fppaIcMaxDeg,
      ic,
    ),
    rule(
      LessItem.lateralTrunkFlexionIc,
      fv[FeatureId.trunkLateralIc],
      (x) => x > LessRules.trunkLateralIcMaxDeg,
      ic,
    ),
    rule(LessItem.stanceWidthWide, fv[FeatureId.stanceWidthIc], (x) => x > LessRules.stanceWideMaxRatio, ic),
    rule(
      LessItem.stanceWidthNarrow,
      fv[FeatureId.stanceWidthIc],
      (x) => x < LessRules.stanceNarrowMinRatio,
      ic,
    ),
    rule(
      LessItem.footPositionToeIn,
      toeIn == null ? null : FeatureValue(toeIn, MeasurementBasis.measured),
      (x) => x < LessRules.toeInMinDeg,
      ic,
    ),
    rule(
      LessItem.footPositionToeOut,
      toeOut == null ? null : FeatureValue(toeOut, MeasurementBasis.measured),
      (x) => x > LessRules.toeOutMaxDeg,
      ic,
    ),
    rule(
      LessItem.symmetricFootContact,
      fv[FeatureId.contactOffset],
      (x) => x > LessRules.contactOffsetMaxMs,
      ic,
    ),
    rule(
      LessItem.kneeFlexionDisplacement,
      fv[FeatureId.kneeFlexionDisplacement],
      (x) => x < LessRules.kneeFlexionDisplacementMinDeg,
      peak,
    ),
    rule(
      LessItem.hipFlexionAtPeak,
      fv[FeatureId.hipFlexionAtPeak],
      (x) => x < LessRules.hipFlexionAtPeakMinDeg,
      peak,
    ),
    rule(
      LessItem.trunkFlexionAtPeak,
      fv[FeatureId.trunkFlexionAtPeak],
      (x) => x < LessRules.trunkFlexionAtPeakMinDeg,
      peak,
    ),
    rule(
      LessItem.kneeValgusDisplacement,
      fv[FeatureId.valgusDisplacement],
      (x) => x > LessRules.valgusDisplacementMaxDeg,
      peak,
    ),
  ];

  // Item 16, joint displacement (soft 0 / average 1 / stiff 2), from peak
  // knee flexion.
  final peakFlexion = fv.kneeFlexionPeakWorst;
  final peakBasis = fv[FeatureId.kneeFlexionPeakLeft]?.basis ?? MeasurementBasis.measured;
  final int? jointPoints = peakFlexion == null
      ? null
      : peakFlexion >= LessRules.softLandingMinDeg
      ? 0
      : peakFlexion < LessRules.stiffLandingMaxDeg
      ? 2
      : 1;
  items.add(
    jointPoints == null
        ? LessItemResult(
            item: LessItem.jointDisplacement,
            state: LessItemState.notMeasurable,
            points: 0,
            frame: peak,
          )
        : LessItemResult(
            item: LessItem.jointDisplacement,
            state: jointPoints > 0 ? LessItemState.flagged : LessItemState.notFlagged,
            points: jointPoints,
            basis: peakBasis,
            frame: peak,
            evidence: FeatureValue(peakFlexion!, peakBasis),
          ),
  );

  // Item 17, overall impression (excellent 0 / average 1 / poor 2): poor with
  // large frontal-plane motion or a stiff landing; excellent with a soft
  // landing and no frontal-plane motion.
  final peakFppa = fv.fppaPeakWorst;
  if (jointPoints == null || peakFppa == null) {
    items.add(
      LessItemResult(
        item: LessItem.overallImpression,
        state: LessItemState.notMeasurable,
        points: 0,
        frame: peak,
      ),
    );
  } else {
    final overall = (peakFppa >= LessRules.largeFrontalMotionDeg || jointPoints == 2)
        ? 2
        : (jointPoints == 0 && peakFppa < LessRules.noFrontalMotionDeg)
        ? 0
        : 1;
    items.add(
      LessItemResult(
        item: LessItem.overallImpression,
        state: overall > 0 ? LessItemState.flagged : LessItemState.notFlagged,
        points: overall,
        basis: peakBasis,
        frame: peak,
        evidence: FeatureValue(peakFppa, MeasurementBasis.measured),
      ),
    );
  }

  assert(items.length == lessItemCount);
  return LessResult(items);
}
