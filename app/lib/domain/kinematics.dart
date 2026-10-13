/// Joint angles from landmarks: simple, documented 2D geometry.
///
/// Every angle shown in the UI (curves, stats, LESS evidence) comes from these
/// functions applied to the landmark sequences, so the skeleton, the curves
/// and the numbers always agree.
library;

import 'dart:math' as math;

import 'pose.dart';

/// How a value was obtained.
enum MeasurementBasis {
  /// Measured in the plane it lives in (e.g. knee flexion from the side view).
  measured,

  /// Inferred from another view (e.g. knee flexion from frontal foreshortening).
  estimated,
}

double _deg(double rad) => rad * 180 / math.pi;

/// Unsigned angle between two vectors, in degrees (0..180).
double angleBetween(Px a, Px b) {
  final la = a.length;
  final lb = b.length;
  if (la == 0 || lb == 0) return 0;
  final c = ((a.x * b.x + a.y * b.y) / (la * lb)).clamp(-1.0, 1.0);
  return _deg(math.acos(c));
}

/// Angle of a vector from straight up, in degrees, positive toward +x.
/// Image y grows downward, so "up" is (0, -1).
double angleFromVertical(Px v) => _deg(math.atan2(v.x, -v.y));

// -----------------------------------------------------------------------------
// Sagittal plane (side camera)
// -----------------------------------------------------------------------------

/// Knee flexion: angle between the thigh (hip->knee) and the shank
/// (knee->ankle). 0 = straight leg.
double kneeFlexion(LandmarkSequence s, int f, Side side) =>
    angleBetween(s.px(f, side.knee) - s.px(f, side.hip), s.px(f, side.ankle) - s.px(f, side.knee));

/// Trunk flexion: hip-centre -> shoulder-centre line from vertical, positive
/// leaning toward the direction of travel (+x in the side view).
double trunkFlexion(LandmarkSequence s, int f) {
  final hip = Px.mid(s.px(f, PoseLandmark.leftHip), s.px(f, PoseLandmark.rightHip));
  final shoulder = Px.mid(s.px(f, PoseLandmark.leftShoulder), s.px(f, PoseLandmark.rightShoulder));
  return angleFromVertical(shoulder - hip);
}

/// Hip flexion: 180 minus the angle between trunk (hip->shoulder) and thigh
/// (hip->knee). 0 = upright with a straight leg.
double hipFlexion(LandmarkSequence s, int f, Side side) {
  final hip = s.px(f, side.hip);
  final shoulder = Px.mid(s.px(f, PoseLandmark.leftShoulder), s.px(f, PoseLandmark.rightShoulder));
  return 180 - angleBetween(shoulder - hip, s.px(f, side.knee) - hip);
}

/// Foot angle: heel->toe line below horizontal, in degrees. Positive = toe
/// lower than heel (plantar flexed, a toe-to-heel landing).
double footAngle(LandmarkSequence s, int f, Side side) {
  final v = s.px(f, side.footIndex) - s.px(f, side.heel);
  return _deg(math.atan2(v.y, v.x.abs()));
}

// -----------------------------------------------------------------------------
// Frontal plane (front camera)
// -----------------------------------------------------------------------------

/// Image x of the body midline (between the hips).
double _midlineX(LandmarkSequence s, int f) =>
    (s.px(f, PoseLandmark.leftHip).x + s.px(f, PoseLandmark.rightHip).x) / 2;

/// Frontal-plane projection angle (FPPA): the angle between thigh and shank
/// as seen from the front. Positive when the knee sits medial to the
/// hip-ankle line (dynamic knee valgus), negative when lateral (varus).
double fppa(LandmarkSequence s, int f, Side side) {
  final hip = s.px(f, side.hip);
  final knee = s.px(f, side.knee);
  final ankle = s.px(f, side.ankle);
  final magnitude = angleBetween(knee - hip, ankle - knee);
  final dy = ankle.y - hip.y;
  if (dy == 0) return 0;
  final lineX = hip.x + (ankle.x - hip.x) * ((knee.y - hip.y) / dy);
  final medialDirection = (_midlineX(s, f) - hip.x).sign;
  final medialOffset = (knee.x - lineX) * medialDirection;
  return medialOffset >= 0 ? magnitude : -magnitude;
}

/// Stance width: ankle separation divided by shoulder width (front view).
/// Medial knee position in the front view (LESS items 5 and 15): how far the
/// knee sits medial to the straight line from the hip to the midfoot (midway
/// between heel and toe), measured horizontally at the knee's height.
///
/// Measured against the hip-midfoot line rather than a vertical through the
/// midfoot: when the feet are wider than the hips an aligned leg slants
/// inward, so a vertical would flag most wide-stance landings.
///
/// Signed medial only: a knee lateral to the line returns 0. Normalised by
/// hip width in the same frame, which, unlike thigh length, does not
/// foreshorten in the front view as the knee bends.
double kneeMedialOffset(LandmarkSequence s, int f, Side side) {
  final hip = s.px(f, side.hip);
  final knee = s.px(f, side.knee);
  final midfoot = Px.mid(s.px(f, side.heel), s.px(f, side.footIndex));
  final hipWidth = (s.px(f, PoseLandmark.leftHip).x - s.px(f, PoseLandmark.rightHip).x).abs();
  final dy = midfoot.y - hip.y;
  if (hipWidth == 0 || dy == 0) return 0;
  final lineX = hip.x + (midfoot.x - hip.x) * ((knee.y - hip.y) / dy);
  final medialDirection = (_midlineX(s, f) - hip.x).sign;
  return math.max(0, (knee.x - lineX) * medialDirection / hipWidth);
}

double stanceWidthRatio(LandmarkSequence s, int f) {
  final ankles = (s.px(f, PoseLandmark.leftAnkle).x - s.px(f, PoseLandmark.rightAnkle).x).abs();
  final shoulders = (s.px(f, PoseLandmark.leftShoulder).x - s.px(f, PoseLandmark.rightShoulder).x).abs();
  return shoulders == 0 ? 0 : ankles / shoulders;
}

/// Lateral trunk flexion: hip-centre -> shoulder-centre line from vertical in
/// the front view, unsigned.
double trunkLateralFlexion(LandmarkSequence s, int f) {
  final hip = Px.mid(s.px(f, PoseLandmark.leftHip), s.px(f, PoseLandmark.rightHip));
  final shoulder = Px.mid(s.px(f, PoseLandmark.leftShoulder), s.px(f, PoseLandmark.rightShoulder));
  return angleFromVertical(shoulder - hip).abs();
}

/// Foot progression angle from the front view, using landmark depth: the
/// heel->toe direction in the ground plane. Positive = toe out.
double footProgression(LandmarkSequence s, int f, Side side) {
  final toe = s.px(f, side.footIndex);
  final heel = s.px(f, side.heel);
  final towardCamera = s.depthPx(f, side.heel) - s.depthPx(f, side.footIndex);
  final outward = (toe.x - heel.x) * (heel.x - _midlineX(s, f)).sign;
  return _deg(math.atan2(outward, towardCamera.abs()));
}

/// Knee flexion estimated from the front view by foreshortening: a segment
/// tilted by angle a toward or away from the camera looks cos(a) as tall as
/// it does upright. Thigh and shank lengths are calibrated on standing frames,
/// then flexion ~= thigh tilt + shank tilt. Used only in single-view capture.
class FrontalKneeFlexionEstimator {
  FrontalKneeFlexionEstimator(this.frontal, {this.calibrationFrames = 20});

  final LandmarkSequence frontal;
  final int calibrationFrames;
  final Map<Side, (double, double)> _lengths = {};

  (double, double) _calibrate(Side side) => _lengths.putIfAbsent(side, () {
    var thigh = 0.0;
    var shank = 0.0;
    final n = math.min(calibrationFrames, frontal.length);
    for (var f = 0; f < n; f++) {
      thigh = math.max(thigh, (frontal.px(f, side.knee).y - frontal.px(f, side.hip).y).abs());
      shank = math.max(shank, (frontal.px(f, side.ankle).y - frontal.px(f, side.knee).y).abs());
    }
    return (thigh, shank);
  });

  double estimate(int f, Side side) {
    final (thighLen, shankLen) = _calibrate(side);
    if (thighLen == 0 || shankLen == 0) return 0;
    double tilt(double apparent, double full) => _deg(math.acos((apparent / full).clamp(0.0, 1.0)));
    final thigh = (frontal.px(f, side.knee).y - frontal.px(f, side.hip).y).abs();
    final shank = (frontal.px(f, side.ankle).y - frontal.px(f, side.knee).y).abs();
    return tilt(thigh, thighLen) + tilt(shank, shankLen);
  }
}

/// Per-frame curves for the results charts and the player overlay.
class KinematicSeries {
  KinematicSeries({
    required this.kneeFlexionLeft,
    required this.kneeFlexionRight,
    required this.fppaLeft,
    required this.fppaRight,
    required this.kneeFlexionBasis,
    this.trunkSeries,
  });

  /// Computes every series from the pose data. Knee flexion is measured from
  /// the side view when present, otherwise estimated from the front view.
  factory KinematicSeries.fromPose(PoseData pose) {
    final frontal = pose.frontal;
    final sagittal = pose.sagittal;
    final n = frontal.length;
    final estimator = sagittal == null ? FrontalKneeFlexionEstimator(frontal) : null;
    double knee(int f, Side side) =>
        sagittal != null ? kneeFlexion(sagittal, f, side) : estimator!.estimate(f, side);
    return KinematicSeries(
      kneeFlexionLeft: [for (var f = 0; f < n; f++) knee(f, Side.left)],
      kneeFlexionRight: [for (var f = 0; f < n; f++) knee(f, Side.right)],
      fppaLeft: [for (var f = 0; f < n; f++) fppa(frontal, f, Side.left)],
      fppaRight: [for (var f = 0; f < n; f++) fppa(frontal, f, Side.right)],
      trunkSeries: sagittal == null ? null : [for (var f = 0; f < n; f++) trunkFlexion(sagittal, f)],
      kneeFlexionBasis: sagittal == null ? MeasurementBasis.estimated : MeasurementBasis.measured,
    );
  }

  final List<double> kneeFlexionLeft;
  final List<double> kneeFlexionRight;
  final List<double> fppaLeft;
  final List<double> fppaRight;

  /// Null in single-view capture (trunk flexion needs the side view).
  final List<double>? trunkSeries;
  final MeasurementBasis kneeFlexionBasis;

  List<double> kneeSeries(Side side) => side == Side.left ? kneeFlexionLeft : kneeFlexionRight;
  List<double> fppaSeries(Side side) => side == Side.left ? fppaLeft : fppaRight;
}
