/// Port of ml/src/aclscreen/kinematics/geometry.py: joint and segment angles,
/// degrees at every boundary.
///
/// Vectorised over frames like the numpy original: a series of points is a
/// `List<Float64List>` (one 2D or 3D point per frame). That matters for
/// degenerate geometry: Python checks the whole series and raises if ANY
/// finite frame is degenerate, so these functions compute every frame first
/// and then throw [DegenerateGeometryError] for the series. NaN gives NaN.
///
/// Axes are passed explicitly, as in Python:
/// - `up`: image pixels (0, -1), because image y increases DOWNWARD
///   ([imageUp]); BlazePose world (0, -1, 0) (y down, like the image).
/// - `forward`: the participant's facing direction.
/// - `right`: the participant's anatomical RIGHT, never camera right.
/// Laterality: side = 'L' | 'R' (anatomical); mirroring swaps L and R.
///
/// Arithmetic follows numpy's order (dot products summed left to right,
/// np.degrees = x * (180 / pi)), so results agree to rounding.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../errors.dart';

typedef Pts = List<Float64List>;

const sides = ['L', 'R'];

/// Image y grows downward, so image up is -y.
final imageUp = Float64List.fromList([0.0, -1.0]);

// Exactly-zero lengths are degenerate; a numerical guard, not a tuned threshold.
const _zero = 0.0;

double _degrees(double rad) => rad * (180.0 / math.pi);

double _dot(Float64List a, Float64List b) {
  var s = a[0] * b[0];
  for (var i = 1; i < a.length; i++) {
    s = s + a[i] * b[i];
  }
  return s;
}

Pts _sub(Pts a, Pts b) => [
  for (var f = 0; f < a.length; f++)
    Float64List.fromList([for (var i = 0; i < a[f].length; i++) a[f][i] - b[f][i]]),
];

/// Same point (an axis) for every frame of a series of length n.
Pts constant(Float64List p, int n) => List.filled(n, p);

/// Norms of a series of vectors; raises if any finite norm is <= 0.
Float64List _norm(Pts v, String what) {
  final n = Float64List.fromList([for (final x in v) math.sqrt(_dot(x, x))]);
  if (n.any((x) => x.isFinite && x <= _zero)) throw DegenerateGeometryError('Zero-length $what');
  return n;
}

/// Normalised image coordinates -> pixels: (x * width, y * height).
Pts toPixels(Pts xyNorm, double width, double height) => [
  for (final p in xyNorm) Float64List.fromList([p[0] * width, p[1] * height]),
];

double _signOf(String side) {
  if (!sides.contains(side)) throw ArgumentError("side must be 'L' or 'R', got $side");
  return side == 'R' ? 1.0 : -1.0;
}

// ---------------------------------------------------------------- basic angles

/// Angle ABC at vertex B, degrees in [0, 180] (arccos of the normalised dot
/// product, clipped to [-1, 1] against rounding).
Float64List jointAngle(Pts a, Pts b, Pts c) {
  final ba = _sub(a, b), bc = _sub(c, b);
  final nba = _norm(ba, 'segment B->A');
  final nbc = _norm(bc, 'segment B->C');
  return Float64List.fromList([
    for (var f = 0; f < ba.length; f++) _degrees(math.acos(_clip(_dot(ba[f], bc[f]) / (nba[f] * nbc[f])))),
  ]);
}

// np.clip propagates NaN.
double _clip(double x) => x.isNaN ? x : (x < -1.0 ? -1.0 : (x > 1.0 ? 1.0 : x));

/// Angle of v from `up`, degrees, positive when v leans toward `toward`,
/// measured in the plane spanned by up and toward.
Float64List signedAngleFrom(Pts v, Float64List up, Float64List toward) {
  final a = [for (final x in v) _dot(x, toward)];
  final b = [for (final x in v) _dot(x, up)];
  _norm([
    for (var f = 0; f < v.length; f++) Float64List.fromList([a[f], b[f]]),
  ], 'segment in the measurement plane');
  return Float64List.fromList([for (var f = 0; f < v.length; f++) _degrees(math.atan2(a[f], b[f]))]);
}

// ---------------------------------------------------------------- sagittal

/// 180 - hip-knee-ankle angle: 0 = straight leg, positive = flexed.
Float64List kneeFlexion(Pts hip, Pts knee, Pts ankle) =>
    Float64List.fromList([for (final x in jointAngle(hip, knee, ankle)) 180.0 - x]);

/// Trunk-thigh flexion (LESS item 2): 180 - shoulder-hip-knee angle.
Float64List hipFlexion(Pts shoulderMid, Pts hip, Pts knee) =>
    Float64List.fromList([for (final x in jointAngle(shoulderMid, hip, knee)) 180.0 - x]);

/// Hip-centre -> shoulder-centre line from vertical in the sagittal plane
/// (up, forward), positive = leaning forward.
Float64List trunkFlexion(Pts hipMid, Pts shoulderMid, Float64List up, Float64List forward) =>
    signedAngleFrom(_sub(shoulderMid, hipMid), up, forward);

/// Foot angle below horizontal in the sagittal plane, + = toe LOWER than the
/// rear foot. v = toe - rear; down = -(v . up); horizontal = |v . forward|.
Float64List footAngle(Pts rear, Pts toe, Float64List up, Float64List forward) {
  final v = _sub(toe, rear);
  final down = [for (final x in v) -_dot(x, up)];
  final horiz = [for (final x in v) _dot(x, forward).abs()];
  _norm([
    for (var f = 0; f < v.length; f++) Float64List.fromList([down[f], horiz[f]]),
  ], 'foot segment in the sagittal plane');
  return Float64List.fromList([for (var f = 0; f < v.length; f++) _degrees(math.atan2(down[f], horiz[f]))]);
}

// ---------------------------------------------------------------- frontal

/// Project points onto the frontal plane: (along right, along up).
Pts frontalCoords(Pts p, Float64List right, Float64List up) => [
  for (final x in p) Float64List.fromList([_dot(x, right), _dot(x, up)]),
];

/// Frontal-plane projection angle, MEDIAL deviation positive (dynamic valgus).
/// Inputs in frontalCoords. Sign + when the knee lies medial to the hip-ankle
/// line at the knee's height; medial = -right for the right leg, +right for
/// the left.
Float64List fppa(Pts hip, Pts knee, Pts ankle, String side) {
  final magnitude = [for (final x in jointAngle(hip, knee, ankle)) 180.0 - x];
  final dz = [for (var f = 0; f < hip.length; f++) ankle[f][1] - hip[f][1]];
  if (dz.any((x) => x.isFinite && x == 0)) {
    throw const DegenerateGeometryError('Hip and ankle at the same height: no hip-ankle line');
  }
  final medial = -_signOf(side);
  return Float64List.fromList([
    for (var f = 0; f < hip.length; f++)
      () {
        final lineX = hip[f][0] + (ankle[f][0] - hip[f][0]) * (knee[f][1] - hip[f][1]) / dz[f];
        final offset = (knee[f][0] - lineX) * medial;
        // np.where(offset >= 0, ...): a NaN offset takes the negative branch.
        return offset >= 0 ? magnitude[f] : -magnitude[f];
      }(),
  ]);
}

Float64List _ratio(List<double> num, List<double> den, String what) {
  if (den.any((x) => x.isFinite && x == 0)) throw DegenerateGeometryError('Zero $what');
  return Float64List.fromList([for (var f = 0; f < num.length; f++) num[f] / den[f]]);
}

/// Knee-to-ankle separation ratio |x_kneeL - x_kneeR| / |x_ankleL - x_ankleR|.
Float64List kasr(Pts kneeL, Pts kneeR, Pts ankleL, Pts ankleR) => _ratio(
  [for (var f = 0; f < kneeL.length; f++) (kneeL[f][0] - kneeR[f][0]).abs()],
  [for (var f = 0; f < kneeL.length; f++) (ankleL[f][0] - ankleR[f][0]).abs()],
  'ankle separation',
);

/// Ankle separation / shoulder separation, mediolateral (LESS items 7, 8).
Float64List stanceWidth(Pts ankleL, Pts ankleR, Pts shoulderL, Pts shoulderR) => _ratio(
  [for (var f = 0; f < ankleL.length; f++) (ankleL[f][0] - ankleR[f][0]).abs()],
  [for (var f = 0; f < ankleL.length; f++) (shoulderL[f][0] - shoulderR[f][0]).abs()],
  'shoulder width',
);

/// Knee position medial to the hip->foot line at the knee's height, in HIP
/// WIDTHS, signed (+ = medial). Clipping at 0 is a LESS-rule step.
Float64List kneeMedialOffset(Pts hip, Pts knee, Pts foot, Pts hipL, Pts hipR, String side) {
  final dz = [for (var f = 0; f < hip.length; f++) foot[f][1] - hip[f][1]];
  if (dz.any((x) => x.isFinite && x == 0)) {
    throw const DegenerateGeometryError('Hip and foot at the same height');
  }
  final s = -_signOf(side);
  final num = [
    for (var f = 0; f < hip.length; f++)
      (knee[f][0] - (hip[f][0] + (foot[f][0] - hip[f][0]) * (knee[f][1] - hip[f][1]) / dz[f])) * s,
  ];
  final width = [for (var f = 0; f < hip.length; f++) (hipL[f][0] - hipR[f][0]).abs()];
  return _ratio(num, width, 'hip width');
}

/// Trunk line from vertical in the frontal plane (frontalCoords input),
/// positive = leaning toward the participant's RIGHT.
Float64List lateralTrunkLean(Pts hipMid, Pts shoulderMid) => signedAngleFrom(
  _sub(shoulderMid, hipMid),
  Float64List.fromList([0.0, 1.0]),
  Float64List.fromList([1.0, 0.0]),
);

/// Foot progression angle in the transverse plane, TOE-OUT positive (LESS
/// 9/10): rear->toe projected on (forward, right), measured from forward.
/// Toe-out is toward +right for the right foot and -right for the left.
Float64List footRotation(Pts rear, Pts toe, Float64List forward, Float64List right, String side) {
  final sign = _signOf(side);
  final out = Float64List.fromList([for (final x in right) sign * x]);
  return signedAngleFrom(_sub(toe, rear), forward, out);
}
