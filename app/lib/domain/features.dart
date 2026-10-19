/// M4: feature extraction at the landing events.
library;

import 'dart:math' as math;

import 'kinematics.dart';
import 'landing_events.dart';
import 'pose.dart';

/// ratio, points and count are the real model's input units (feature_dictionary.csv).
enum FeatureUnit { degrees, shoulderWidths, hipWidths, milliseconds, ratio, points, count }

/// Named features with units. Display names live in the strings file.
enum FeatureId {
  kneeFlexionIcLeft(FeatureUnit.degrees),
  kneeFlexionIcRight(FeatureUnit.degrees),
  kneeFlexionPeakLeft(FeatureUnit.degrees),
  kneeFlexionPeakRight(FeatureUnit.degrees),

  /// Mean over both legs of peak minus IC flexion.
  kneeFlexionDisplacement(FeatureUnit.degrees),
  fppaIcLeft(FeatureUnit.degrees),
  fppaIcRight(FeatureUnit.degrees),
  fppaPeakLeft(FeatureUnit.degrees),
  fppaPeakRight(FeatureUnit.degrees),

  /// Larger of the two legs' FPPA increase from IC to peak flexion.
  valgusDisplacement(FeatureUnit.degrees),
  hipFlexionIc(FeatureUnit.degrees),
  hipFlexionAtPeak(FeatureUnit.degrees),
  trunkFlexionIc(FeatureUnit.degrees),
  trunkFlexionAtPeak(FeatureUnit.degrees),
  trunkLateralIc(FeatureUnit.degrees),
  stanceWidthIc(FeatureUnit.shoulderWidths),
  footAngleIcLeft(FeatureUnit.degrees),
  footAngleIcRight(FeatureUnit.degrees),
  footProgressionLeft(FeatureUnit.degrees),
  footProgressionRight(FeatureUnit.degrees),
  contactOffset(FeatureUnit.milliseconds),

  /// Medial distance of the knee from the hip-midfoot line at initial
  /// contact, worse leg, in hip widths (lateral = 0). LESS item 5.
  kneeMedialOffsetIc(FeatureUnit.hipWidths),

  /// The same distance at the frame of maximum medial knee excursion from
  /// initial contact to peak knee flexion, worse leg. LESS item 15.
  kneeMedialOffsetMax(FeatureUnit.hipWidths);

  const FeatureId(this.unit);

  final FeatureUnit unit;
}

class FeatureValue {
  const FeatureValue(this.value, this.basis, {this.frame});

  final double value;
  final MeasurementBasis basis;

  /// The frame the value was taken at, when it is not simply initial
  /// contact or peak flexion (e.g. the frame of maximum medial knee
  /// excursion). The player jumps here.
  final int? frame;
}

/// Features for one trial. A missing key means "not measurable in this view".
class FeatureVector {
  const FeatureVector(this.values);

  final Map<FeatureId, FeatureValue> values;

  FeatureValue? operator [](FeatureId id) => values[id];

  double? value(FeatureId id) => values[id]?.value;

  bool has(FeatureId id) => values.containsKey(id);

  /// Larger (worse) of the two legs' FPPA at IC.
  double? get fppaIcWorst => _maxOf(FeatureId.fppaIcLeft, FeatureId.fppaIcRight);

  /// Smaller (worse) of the two legs' knee flexion at IC.
  double? get kneeFlexionIcWorst => _minOf(FeatureId.kneeFlexionIcLeft, FeatureId.kneeFlexionIcRight);

  double? get kneeFlexionPeakWorst => _minOf(FeatureId.kneeFlexionPeakLeft, FeatureId.kneeFlexionPeakRight);

  double? get fppaPeakWorst => _maxOf(FeatureId.fppaPeakLeft, FeatureId.fppaPeakRight);

  double? _maxOf(FeatureId a, FeatureId b) {
    final x = value(a);
    final y = value(b);
    return x == null || y == null ? (x ?? y) : math.max(x, y);
  }

  double? _minOf(FeatureId a, FeatureId b) {
    final x = value(a);
    final y = value(b);
    return x == null || y == null ? (x ?? y) : math.min(x, y);
  }
}

/// Extracts features at IC and KFmax. Sagittal features are omitted in
/// single-view capture, except knee flexion, which is estimated.
///
/// Needs per-leg events (each leg's IC and KFmax). Trial-level events
/// ([LandingEvents.trial], the real pipeline's, D-027) have none, and per-leg
/// features can't be placed without approximating (D-027 4), so the result is
/// null and the caller reports the trial as unable to assess. A plain check,
/// not an assert: asserts are stripped from profile and release builds.
FeatureVector? extractFeatures(PoseData pose, KinematicSeries k, LandingEvents e) {
  if (!e.hasSides) return null;
  final frontal = pose.frontal;
  final sagittal = pose.sagittal;
  final ic = e.icFrame;
  final kneeBasis = k.kneeFlexionBasis;
  const measured = MeasurementBasis.measured;
  final v = <FeatureId, FeatureValue>{};

  for (final side in Side.values) {
    final ev = e.of(side);
    final left = side == Side.left;
    final flexIc = k.kneeSeries(side)[ev.icFrame];
    final flexPeak = k.kneeSeries(side)[ev.kfmaxFrame];
    v[left ? FeatureId.kneeFlexionIcLeft : FeatureId.kneeFlexionIcRight] = FeatureValue(flexIc, kneeBasis);
    v[left ? FeatureId.kneeFlexionPeakLeft : FeatureId.kneeFlexionPeakRight] = FeatureValue(
      flexPeak,
      kneeBasis,
    );
    v[left ? FeatureId.fppaIcLeft : FeatureId.fppaIcRight] = FeatureValue(
      k.fppaSeries(side)[ev.icFrame],
      measured,
    );
    v[left ? FeatureId.fppaPeakLeft : FeatureId.fppaPeakRight] = FeatureValue(
      k.fppaSeries(side)[ev.kfmaxFrame],
      measured,
    );
    v[left ? FeatureId.footProgressionLeft : FeatureId.footProgressionRight] = FeatureValue(
      footProgression(frontal, ev.icFrame, side),
      measured,
    );
    if (sagittal != null) {
      v[left ? FeatureId.footAngleIcLeft : FeatureId.footAngleIcRight] = FeatureValue(
        footAngle(sagittal, ev.icFrame, side),
        measured,
      );
    }
  }

  double mean(List<double> xs) => xs.reduce((a, b) => a + b) / xs.length;
  v[FeatureId.kneeFlexionDisplacement] = FeatureValue(
    mean([
      for (final side in Side.values)
        k.kneeSeries(side)[e.of(side).kfmaxFrame] - k.kneeSeries(side)[e.of(side).icFrame],
    ]),
    kneeBasis,
  );
  v[FeatureId.valgusDisplacement] = FeatureValue(
    [
      for (final side in Side.values)
        k.fppaSeries(side)[e.of(side).kfmaxFrame] - k.fppaSeries(side)[e.of(side).icFrame],
    ].reduce(math.max),
    measured,
  );
  // Medial knee position (LESS items 5 and 15), worse leg.
  final medialIc = [
    for (final side in Side.values) (kneeMedialOffset(frontal, e.of(side).icFrame, side), e.of(side).icFrame),
  ].reduce((a, b) => b.$1 > a.$1 ? b : a);
  v[FeatureId.kneeMedialOffsetIc] = FeatureValue(medialIc.$1, measured, frame: medialIc.$2);
  final medialMax = [
    for (final side in Side.values)
      for (var f = e.of(side).icFrame; f <= e.of(side).kfmaxFrame; f++)
        (kneeMedialOffset(frontal, f, side), f),
  ].reduce((a, b) => b.$1 > a.$1 ? b : a);
  v[FeatureId.kneeMedialOffsetMax] = FeatureValue(medialMax.$1, measured, frame: medialMax.$2);
  v[FeatureId.stanceWidthIc] = FeatureValue(stanceWidthRatio(frontal, ic), measured);
  v[FeatureId.trunkLateralIc] = FeatureValue(trunkLateralFlexion(frontal, ic), measured);
  v[FeatureId.contactOffset] = FeatureValue(((e.right.icFrame - e.left.icFrame) / e.fps * 1000).abs(), measured);

  if (sagittal != null) {
    final peak = e.kfmaxFrame;
    v[FeatureId.hipFlexionIc] = FeatureValue(
      mean([for (final side in Side.values) hipFlexion(sagittal, ic, side)]),
      measured,
    );
    v[FeatureId.hipFlexionAtPeak] = FeatureValue(
      mean([for (final side in Side.values) hipFlexion(sagittal, peak, side)]),
      measured,
    );
    v[FeatureId.trunkFlexionIc] = FeatureValue(trunkFlexion(sagittal, ic), measured);
    v[FeatureId.trunkFlexionAtPeak] = FeatureValue(trunkFlexion(sagittal, peak), measured);
  }
  return FeatureVector(v);
}
