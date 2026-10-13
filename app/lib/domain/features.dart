/// M4: feature extraction at the landing events.
library;

import 'dart:math' as math;

import 'kinematics.dart';
import 'landing_events.dart';
import 'pose.dart';

enum FeatureUnit { degrees, shoulderWidths, milliseconds }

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
  contactOffset(FeatureUnit.milliseconds);

  const FeatureId(this.unit);

  final FeatureUnit unit;
}

class FeatureValue {
  const FeatureValue(this.value, this.basis);

  final double value;
  final MeasurementBasis basis;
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
FeatureVector extractFeatures(PoseData pose, KinematicSeries k, LandingEvents e) {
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
  v[FeatureId.stanceWidthIc] = FeatureValue(stanceWidthRatio(frontal, ic), measured);
  v[FeatureId.trunkLateralIc] = FeatureValue(trunkLateralFlexion(frontal, ic), measured);
  v[FeatureId.contactOffset] = FeatureValue(e.contactOffsetMs.abs(), measured);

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
