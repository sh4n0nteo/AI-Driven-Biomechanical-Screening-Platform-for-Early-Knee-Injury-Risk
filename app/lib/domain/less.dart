/// LESS checklist: the 17 items, their metadata and one run's item results.
///
/// The LESS is normally scored by a trained rater from video. The pipeline's
/// port of the frozen rules (app/lib/pipeline/labels/less_rules.dart, D-014)
/// scores each item; every threshold, band and tag comes from
/// shared/less_rules.json.
library;

import 'kinematics.dart';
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

enum LessItemState { flagged, notFlagged, notMeasurable }

class LessItemResult {
  const LessItemResult({
    required this.item,
    required this.state,
    required this.points,
    this.basis = MeasurementBasis.measured,
    this.frame,
  });

  final LessItem item;
  final LessItemState state;

  /// Error points (0..item.maxPoints). Zero when not measurable.
  final int points;
  final MeasurementBasis basis;

  /// Frame the item is judged at; the player jumps here.
  final int? frame;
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
