/// LESS checklist: the 17 items, their metadata and automated scoring.
///
/// The LESS is normally scored by a trained rater from video. These rules
/// score each item with a threshold on a measured feature. Every threshold,
/// band and tag comes from shared/less_rules.json through [LessRules].
library;

import 'dart:math' as math;

import 'capture.dart';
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
  medialKneePositionIc(5, LessGroup.initialContact, LessPlane.frontal),
  lateralTrunkFlexionIc(6, LessGroup.initialContact, LessPlane.frontal),
  stanceWidthWide(7, LessGroup.initialContact, LessPlane.frontal),
  stanceWidthNarrow(8, LessGroup.initialContact, LessPlane.frontal),
  footPositionToeOut(9, LessGroup.initialContact, LessPlane.frontal),
  footPositionToeIn(10, LessGroup.initialContact, LessPlane.frontal),
  symmetricFootContact(11, LessGroup.initialContact, LessPlane.frontal),
  kneeFlexionDisplacement(12, LessGroup.peakFlexion, LessPlane.sagittal),
  hipFlexionDisplacement(13, LessGroup.peakFlexion, LessPlane.sagittal),
  trunkFlexionDisplacement(14, LessGroup.peakFlexion, LessPlane.sagittal),
  medialKneeDisplacement(15, LessGroup.peakFlexion, LessPlane.frontal),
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

  /// The item's status in the rule table.
  LessItemSource get source => spec.tag;

  /// Which part of the rule is published and which is an operational choice.
  LessRuleBasis get basis => spec.basis;

  List<RuleThreshold> get thresholds => spec.thresholds.values.toList();
}

/// What an item needs when only one foot's landing was detected (D-033).
enum FootScope {
  /// Measured on each leg: scored from the leg that landed, and labelled with it.
  perFoot,

  /// Needs both feet (bilateral, or a two-leg average), or is built from such items.
  bothFeet,

  /// A whole-body (trunk) measure at the landed foot's contact.
  trunk,
}

extension LessItemFeet on LessItem {
  /// D-033's owner-approved table.
  FootScope get footScope => switch (number) {
    1 || 4 || 5 || 9 || 10 || 15 => FootScope.perFoot,
    3 || 6 || 14 => FootScope.trunk,
    _ => FootScope.bothFeet, // 2, 7, 8, 11, 12, 13, and 16, 17 built from them
  };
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
    this.leg,
    this.needsBothFeet = false,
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

  /// Scored from this leg only: the other foot's landing wasn't detected (D-033).
  final ParticipantSide? leg;

  /// Not assessed because it needs both feet and only one landed (D-033).
  final bool needsBothFeet;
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

/// Scores all 17 items from the features, following the rule table in
/// shared/less_rules.json. Items whose features are missing (sagittal items
/// in single-view capture) come back not measurable.
LessResult scoreLess(FeatureVector fv, LandingEvents events) {
  final ic = events.icFrame;
  final peak = events.kfmaxFrame;
  final rules = LessRules.current;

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
      frame: evidence.frame ?? frame,
      evidence: evidence,
    );
  }

  FeatureValue? worst(double? value, FeatureId source) {
    final basis = fv[source]?.basis;
    return value == null || basis == null ? null : FeatureValue(value, basis);
  }

  FeatureValue? pick(FeatureId a, FeatureId b, double Function(double, double) choose) {
    final x = fv.value(a);
    final y = fv.value(b);
    return x == null || y == null ? null : FeatureValue(choose(x, y), MeasurementBasis.measured);
  }

  FeatureValue? increase(FeatureId atPeak, FeatureId atIc) {
    final a = fv[atPeak];
    final b = fv[atIc];
    return a == null || b == null ? null : FeatureValue(a.value - b.value, _weaker(a.basis, b.basis));
  }

  // Foot progression is positive when the toes point out, negative when in.
  final toeOut = pick(FeatureId.footProgressionLeft, FeatureId.footProgressionRight, math.max);
  final toeIn = pick(FeatureId.footProgressionLeft, FeatureId.footProgressionRight, math.min);
  final footAngle = pick(FeatureId.footAngleIcLeft, FeatureId.footAngleIcRight, math.min);
  final toeFirst = LessRules.toeFirstMinDeg.value;

  final items = <LessItemResult>[
    // 1. Knee flexion at IC below the published minimum.
    rule(
      LessItem.kneeFlexionIc,
      worst(fv.kneeFlexionIcWorst, FeatureId.kneeFlexionIcLeft),
      (x) => x < LessRules.kneeFlexionIcMinDeg.value,
      ic,
    ),
    // 2. Thigh in line with the trunk.
    rule(LessItem.hipFlexionIc, fv[FeatureId.hipFlexionIc], (x) => x <= LessRules.hipInLineMaxDeg.value, ic),
    // 3. Trunk vertical or extended relative to the hips.
    rule(
      LessItem.trunkFlexionIc,
      fv[FeatureId.trunkFlexionIc],
      (x) => x <= LessRules.trunkUprightMaxDeg.value,
      ic,
    ),
    // 4. Heel contacts before or with the forefoot (not toe-first).
    rule(LessItem.anklePlantarFlexionIc, footAngle, (x) => x < toeFirst, ic),
    // 5. Knee medial to the hip-midfoot line at IC.
    rule(
      LessItem.medialKneePositionIc,
      fv[FeatureId.kneeMedialOffsetIc],
      (x) => x > LessRules.medialKneeTolerance.value,
      ic,
    ),
    // 6. Trunk leans sideways beyond the tolerance.
    rule(
      LessItem.lateralTrunkFlexionIc,
      fv[FeatureId.trunkLateralIc],
      (x) => x > LessRules.trunkLateralIcMaxDeg.value,
      ic,
    ),
    // 7 and 8. Feet wider or narrower than shoulder width, beyond the margin.
    rule(
      LessItem.stanceWidthWide,
      fv[FeatureId.stanceWidthIc],
      (x) => x > _shoulderWidth + LessRules.stanceWideMargin.value,
      ic,
    ),
    rule(
      LessItem.stanceWidthNarrow,
      fv[FeatureId.stanceWidthIc],
      (x) => x < _shoulderWidth - LessRules.stanceNarrowMargin.value,
      ic,
    ),
    // 9 and 10. Foot rotated out or in beyond the published limit.
    rule(LessItem.footPositionToeOut, toeOut, (x) => x > LessRules.toeOutMaxDeg.value, ic),
    rule(LessItem.footPositionToeIn, toeIn, (x) => -x > LessRules.toeInMaxDeg.value, ic),
    _symmetricContact(fv, ic, toeFirst),
    // 12. Knee flexes less than the published minimum after contact.
    rule(
      LessItem.kneeFlexionDisplacement,
      fv[FeatureId.kneeFlexionDisplacement],
      (x) => x < LessRules.kneeFlexionDisplacementMinDeg.value,
      peak,
    ),
    // 13 and 14. Hip / trunk flexion at KFmax not greater than at IC.
    rule(
      LessItem.hipFlexionDisplacement,
      increase(FeatureId.hipFlexionAtPeak, FeatureId.hipFlexionIc),
      (x) => x <= LessRules.hipMinIncreaseDeg.value,
      peak,
    ),
    rule(
      LessItem.trunkFlexionDisplacement,
      increase(FeatureId.trunkFlexionAtPeak, FeatureId.trunkFlexionIc),
      (x) => x <= LessRules.trunkMinIncreaseDeg.value,
      peak,
    ),
    // 15. At maximum medial knee excursion, knee medial to the hip-midfoot
    // line. The player jumps to that frame.
    rule(
      LessItem.medialKneeDisplacement,
      fv[FeatureId.kneeMedialOffsetMax],
      (x) => x > LessRules.medialKneeDisplacementTolerance.value,
      peak,
    ),
  ];

  // 16. Joint displacement (soft 0 / average 1 / stiff 2): summed sagittal
  // trunk, hip and knee flexion from initial contact to peak knee flexion.
  final parts = [
    increase(FeatureId.trunkFlexionAtPeak, FeatureId.trunkFlexionIc),
    increase(FeatureId.hipFlexionAtPeak, FeatureId.hipFlexionIc),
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

  items.add(_overallImpression(items, rules.overallImpression, peak));
  assert(items.length == lessItemCount);
  return LessResult(items);
}

/// 11. Feet land beyond the timing tolerance apart, or one lands toe-first
/// and the other does not. Without the side view only timing can be checked,
/// so a clear result is marked estimated.
LessItemResult _symmetricContact(FeatureVector fv, int ic, double toeFirst) {
  final offset = fv[FeatureId.contactOffset];
  final left = fv.value(FeatureId.footAngleIcLeft);
  final right = fv.value(FeatureId.footAngleIcRight);
  if (offset == null) {
    return LessItemResult(
      item: LessItem.symmetricFootContact,
      state: LessItemState.notMeasurable,
      points: 0,
      frame: ic,
    );
  }
  final patternKnown = left != null && right != null;
  final patternsDiffer = patternKnown && (left >= toeFirst) != (right >= toeFirst);
  final error = offset.value > LessRules.contactOffsetMaxMs.value || patternsDiffer;
  return LessItemResult(
    item: LessItem.symmetricFootContact,
    state: error ? LessItemState.flagged : LessItemState.notFlagged,
    points: error ? 1 : 0,
    basis: error || patternKnown ? offset.basis : MeasurementBasis.estimated,
    frame: ic,
    evidence: offset,
  );
}

/// 17. Overall impression, built from the published definition: 0 = soft
/// landing with no frontal or transverse motion; 2 = large frontal or
/// transverse motion, or a stiff landing with some; 1 = everything else.
///
/// When an input is not measurable, every value it could take is tried; the
/// item is scored only if they all give the same answer.
LessItemResult _overallImpression(List<LessItemResult> scored, OverallImpressionRule rule, int frame) {
  LessItemResult of(LessItem i) => scored.firstWhere((r) => r.item == i);
  final joint = of(LessItem.jointDisplacement);
  final inputs = [joint, for (final i in rule.frontalTransverseItems) of(i)];
  final unknown = [
    for (final r in inputs)
      if (r.state == LessItemState.notMeasurable) r.item,
  ];

  int score(int jointPoints, Set<LessItem> flagged) {
    final anyFrontal = rule.frontalTransverseItems.any(flagged.contains);
    if (flagged.contains(rule.largeMotionItem) || (jointPoints == 2 && anyFrontal)) return 2;
    if (jointPoints == 0 && !anyFrontal) return 0;
    return 1;
  }

  final known = {
    for (final i in rule.frontalTransverseItems)
      if (of(i).state == LessItemState.flagged) i,
  };
  final jointOptions = joint.state == LessItemState.notMeasurable ? const [0, 1, 2] : [joint.points];
  final frontalUnknown = unknown.where((i) => i != LessItem.jointDisplacement).toList();
  final combinations = 1 << frontalUnknown.length;
  final outcomes = <int>{
    for (final j in jointOptions)
      for (var mask = 0; mask < combinations; mask++)
        score(j, {
          ...known,
          for (final (k, i) in frontalUnknown.indexed)
            if (mask & (1 << k) != 0) i,
        }),
  };
  if (outcomes.length != 1) {
    return LessItemResult(
      item: LessItem.overallImpression,
      state: LessItemState.notMeasurable,
      points: 0,
      frame: frame,
    );
  }
  final points = outcomes.single;
  final basis = inputs
      .where((r) => r.state != LessItemState.notMeasurable)
      .map((r) => r.basis)
      .fold(MeasurementBasis.measured, _weaker);
  return LessItemResult(
    item: LessItem.overallImpression,
    state: points > 0 ? LessItemState.flagged : LessItemState.notFlagged,
    points: points,
    basis: basis,
    frame: frame,
  );
}

/// Stance width is measured in shoulder widths, and LESS compares it with
/// shoulder width itself (the published definition); only the margin either
/// side is a provisional value, read from the rule file.
const double _shoulderWidth = 1;

MeasurementBasis _weaker(MeasurementBasis a, MeasurementBasis b) =>
    a == MeasurementBasis.estimated || b == MeasurementBasis.estimated ? MeasurementBasis.estimated : a;
