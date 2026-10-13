/// Deterministic synthetic drop vertical jump (DVJ).
///
/// A 33-landmark skeleton steps off a 30 cm box, lands, flexes, rebounds and
/// lands again, at 60 fps for 2.5 s. Motion is defined in 3D (metres) and
/// projected to a front and a side camera, so every angle the UI shows is
/// computed from these landmarks by the same domain code a real pose model
/// would feed. Parameters set the movement pattern (valgus, flexion depth,
/// trunk lean, stance width, contact asymmetry).
library;

import 'dart:math' as math;

import '../../domain/domain.dart';

/// Seeded xorshift32 generator. Hand-written rather than dart:math Random so
/// the sequence is identical on the Dart VM (tests) and in JavaScript.
class SeededRandom {
  SeededRandom(int seed) : _state = (seed == 0 ? 0x9E3779B9 : seed) & 0xFFFFFFFF;

  int _state;

  /// Uniform in [0, 1).
  double next() {
    var x = _state;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _state = x & 0xFFFFFFFF;
    return _state / 4294967296.0;
  }

  /// Standard normal (Box-Muller).
  double gaussian() {
    final u1 = math.max(next(), 1e-12);
    final u2 = next();
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }
}

/// Landmarks whose visibility collapses over a frame range (e.g. feet
/// occluded or out of frame during landing).
class VisibilityDropout {
  const VisibilityDropout({
    required this.landmarks,
    required this.startFrame,
    required this.endFrame,
    this.level = 0.3,
    this.view,
  });

  final Set<PoseLandmark> landmarks;
  final int startFrame;

  /// Inclusive.
  final int endFrame;
  final double level;

  /// Null = both cameras.
  final CameraView? view;
}

class DvjParams {
  const DvjParams({
    required this.seed,
    this.icKneeFlexionDeg = 30,
    this.peakKneeFlexionDeg = 85,
    this.icValgusDeg = 3,
    this.peakValgusDeg = 6,
    this.trunkLeanIcDeg = 15,
    this.trunkLeanPeakDeg = 35,
    this.lateralTrunkDeg = 2,
    this.stanceWidthRatio = 1.1,
    this.contactAsymmetryMs = 8,
    this.toeAngleIcDeg = 20,
    this.footProgressionDeg = 8,
    this.noise = 0.001,
    this.dropouts = const [],
    this.dropFromBox = true,
    this.twoView = true,
  });

  final int seed;
  final double icKneeFlexionDeg;
  final double peakKneeFlexionDeg;
  final double icValgusDeg;
  final double peakValgusDeg;
  final double trunkLeanIcDeg;
  final double trunkLeanPeakDeg;
  final double lateralTrunkDeg;

  /// Ankle separation at landing, in shoulder widths.
  final double stanceWidthRatio;

  /// Right foot contacts this long after the left.
  final double contactAsymmetryMs;

  /// Toe-down angle at contact (positive = toe first).
  final double toeAngleIcDeg;

  /// Toe-out angle (negative = toe-in).
  final double footProgressionDeg;

  /// Landmark jitter, as a fraction of image size (1 sd).
  final double noise;
  final List<VisibilityDropout> dropouts;

  /// False: the athlete squats on the floor without a drop (no landing).
  final bool dropFromBox;
  final bool twoView;
}

/// What the generator intended, for tests that check detection and geometry.
class DvjGroundTruth {
  const DvjGroundTruth({required this.icFrameLeft, required this.icFrameRight});

  final int? icFrameLeft;
  final int? icFrameRight;
}

class SyntheticTrial {
  const SyntheticTrial(this.pose, this.truth);

  final PoseData pose;
  final DvjGroundTruth truth;
}

// -----------------------------------------------------------------------------
// Geometry helpers
// -----------------------------------------------------------------------------

class _V3 {
  const _V3(this.x, this.y, this.z);

  final double x; // lateral, + = athlete's left
  final double y; // up
  final double z; // forward (direction of travel)

  _V3 operator +(_V3 o) => _V3(x + o.x, y + o.y, z + o.z);
  _V3 operator -(_V3 o) => _V3(x - o.x, y - o.y, z - o.z);
  _V3 operator *(double k) => _V3(x * k, y * k, z * k);
}

double _rad(double deg) => deg * math.pi / 180;
double _lerp(double a, double b, double t) => a + (b - a) * t;
double _smooth(double t) {
  final c = t.clamp(0.0, 1.0);
  return c * c * (3 - 2 * c);
}

double _easeOut(double t) => math.sin(t.clamp(0.0, 1.0) * math.pi / 2);

// Anthropometry (metres), roughly a 1.75 m adult.
const double _thigh = 0.45;
const double _shank = 0.43;
const double _ankleHeight = 0.08;
const double _hipHalf = 0.11;
const double _shoulderHalf = 0.19;
const double _torso = 0.52;
const double _boxHeight = 0.30;
const double _boxZ = -0.45;
const double _g = 9.81;

// Thigh and shank share knee flexion in these proportions (sagittal).
const double _thighShare = 0.55;
const double _shankShare = 0.45;

double _legVertical(double kneeDeg) =>
    _thigh * math.cos(_rad(_thighShare * kneeDeg)) + _shank * math.cos(_rad(_shankShare * kneeDeg));

/// Pelvis forward offset relative to the ankle for a given knee flexion.
double _pelvisForward(double kneeDeg) =>
    _shank * math.sin(_rad(_shankShare * kneeDeg)) - _thigh * math.sin(_rad(_thighShare * kneeDeg));

/// Ballistic height at time t of a flight from y0 to y1 lasting duration.
double _ballistic(double y0, double y1, double duration, double t) {
  final v0 = (y1 - y0 + _g * duration * duration / 2) / duration;
  return y0 + v0 * t - _g * t * t / 2;
}

/// Two-link inverse kinematics in the sagittal (z, y) plane: knee position
/// for a hip and ankle, choosing the forward-bending solution. Segment
/// lengths are preserved, so measured flexion is real geometry.
_V3 _kneeIk(_V3 hip, _V3 ankle) {
  final dz = ankle.z - hip.z;
  final dy = ankle.y - hip.y;
  final d = math.sqrt(dz * dz + dy * dy).clamp((_thigh - _shank).abs() + 1e-6, _thigh + _shank - 1e-6);
  final a = math.acos(((_thigh * _thigh + d * d - _shank * _shank) / (2 * _thigh * d)).clamp(-1.0, 1.0));
  final base = math.atan2(dy, dz);
  final k1 = (z: hip.z + _thigh * math.cos(base + a), y: hip.y + _thigh * math.sin(base + a));
  final k2 = (z: hip.z + _thigh * math.cos(base - a), y: hip.y + _thigh * math.sin(base - a));
  final k = k1.z > k2.z ? k1 : k2;
  final x = _lerp(hip.x, ankle.x, _thigh / (_thigh + _shank));
  return _V3(x, k.y, k.z);
}

// -----------------------------------------------------------------------------
// Generator
// -----------------------------------------------------------------------------

const double _fps = 60;
const double _duration = 2.5;
const int _imageWidth = 1080;
const int _imageHeight = 1920;

/// Metres per pixel: the frame shows about 2.7 m of height.
const double _mpp = 2.7 / _imageHeight;

SyntheticTrial generateDvj(DvjParams p) {
  final rng = SeededRandom(p.seed);
  final n = (_duration * _fps).round();

  // Timeline (seconds).
  const tStep = 0.45;
  const tIcL = 0.72;
  final tIcR = tIcL + p.contactAsymmetryMs / 1000;
  const tKf = tIcL + 0.15;
  const tTo = tKf + 0.22;
  const tL2 = tTo + 0.38;

  double knee(double t) {
    if (!p.dropFromBox) {
      // Floor squat: down and up, no flight.
      if (t < 0.5) return 4;
      if (t < 1.2) return _lerp(4, 70, _smooth((t - 0.5) / 0.7));
      return _lerp(70, 4, _smooth((t - 1.2) / 0.6));
    }
    if (t < tStep) return 4;
    if (t < tIcL) return _lerp(4, p.icKneeFlexionDeg, _smooth((t - tStep) / (tIcL - tStep)));
    if (t < tKf) return _lerp(p.icKneeFlexionDeg, p.peakKneeFlexionDeg, _easeOut((t - tIcL) / (tKf - tIcL)));
    if (t < tTo) return _lerp(p.peakKneeFlexionDeg, 6, _smooth((t - tKf) / (tTo - tKf)));
    if (t < tL2) return _lerp(6, 14, (t - tTo) / (tL2 - tTo));
    if (t < tL2 + 0.18) return _lerp(14, 45, _easeOut((t - tL2) / 0.18));
    return _lerp(45, 6, _smooth((t - tL2 - 0.18) / 0.5));
  }

  double valgus(double t) {
    if (!p.dropFromBox) return 0;
    if (t < tIcL - 0.06) return 0;
    if (t < tIcL) return _lerp(0, p.icValgusDeg, _smooth((t - tIcL + 0.06) / 0.06));
    if (t < tKf) return _lerp(p.icValgusDeg, p.peakValgusDeg, _easeOut((t - tIcL) / (tKf - tIcL)));
    if (t < tTo) return _lerp(p.peakValgusDeg, 0, _smooth((t - tKf) / (tTo - tKf)));
    if (t >= tL2 && t < tL2 + 0.3) return 3 * math.sin((t - tL2) / 0.3 * math.pi);
    return 0;
  }

  double trunk(double t) {
    if (!p.dropFromBox) {
      return t < 0.5 ? 4 : _lerp(4, 30, math.sin(((t - 0.5) / 1.3).clamp(0.0, 1.0) * math.pi));
    }
    if (t < tStep) return 4;
    if (t < tIcL) return _lerp(4, p.trunkLeanIcDeg, _smooth((t - tStep) / (tIcL - tStep)));
    if (t < tKf) return _lerp(p.trunkLeanIcDeg, p.trunkLeanPeakDeg, _easeOut((t - tIcL) / (tKf - tIcL)));
    if (t < tTo) return _lerp(p.trunkLeanPeakDeg, 5, _smooth((t - tKf) / (tTo - tKf)));
    if (t < tL2) return 5;
    if (t < tL2 + 0.18) return _lerp(5, 15, _easeOut((t - tL2) / 0.18));
    return _lerp(15, 5, _smooth((t - tL2 - 0.18) / 0.5));
  }

  double lateral(double t) {
    if (!p.dropFromBox || t < tIcL) return 0;
    if (t < tKf) return _lerp(0, p.lateralTrunkDeg, _smooth((t - tIcL) / (tKf - tIcL)));
    if (t < tTo) return _lerp(p.lateralTrunkDeg, 0, _smooth((t - tKf) / (tTo - tKf)));
    return 0;
  }

  /// Toe-down angle: set at contact, foot flattens over 80 ms.
  double toe(double t, double tIc) {
    if (!p.dropFromBox || t < tStep) return 0;
    if (t < tIc) return p.toeAngleIcDeg;
    if (t < tIc + 0.08) return _lerp(p.toeAngleIcDeg, 0, _smooth((t - tIc) / 0.08));
    if (t >= tTo - 0.06 && t < tTo) return _lerp(0, 15, _smooth((t - tTo + 0.06) / 0.06));
    if (t >= tTo && t < tL2) return 15;
    if (t >= tL2 && t < tL2 + 0.08) return _lerp(15, 0, (t - tL2) / 0.08);
    return 0;
  }

  double armSwing(double t) {
    if (!p.dropFromBox) {
      return t < 0.5 ? 10 : _lerp(10, 70, math.sin(((t - 0.5) / 1.3).clamp(0.0, 1.0) * math.pi));
    }
    if (t < tStep) return 10;
    if (t < tKf) return _lerp(10, 45, _smooth((t - tStep) / (tKf - tStep)));
    if (t < tTo + 0.1) return _lerp(45, 150, _smooth((t - tKf) / (tTo + 0.1 - tKf)));
    if (t < tL2 + 0.2) return _lerp(150, 40, _smooth((t - tTo - 0.1) / (tL2 + 0.1 - tTo)));
    return _lerp(40, 10, _smooth((t - tL2 - 0.2) / 0.5));
  }

  // Pelvis trajectory.
  final yBoxStart = _boxHeight + _ankleHeight + _legVertical(knee(tStep));
  final zBoxStart = _boxZ + _pelvisForward(knee(tStep));
  double groundPelvisY(double t) => _ankleHeight + _legVertical(knee(t));

  ({double y, double z}) pelvis(double t) {
    if (!p.dropFromBox) return (y: groundPelvisY(t), z: _pelvisForward(knee(t)));
    if (t < tStep) {
      return (y: _boxHeight + _ankleHeight + _legVertical(knee(t)), z: _boxZ + _pelvisForward(knee(t)));
    }
    if (t < tIcL) {
      final u = t - tStep;
      final zEnd = _pelvisForward(knee(tIcL));
      return (
        y: _ballistic(yBoxStart, groundPelvisY(tIcL), tIcL - tStep, u),
        z: _lerp(zBoxStart, zEnd, u / (tIcL - tStep)),
      );
    }
    if (t < tTo) return (y: groundPelvisY(t), z: _pelvisForward(knee(t)));
    if (t < tL2) {
      final u = t - tTo;
      return (
        y: _ballistic(groundPelvisY(tTo), groundPelvisY(tL2), tL2 - tTo, u),
        z: _lerp(_pelvisForward(knee(tTo)), 0.10 + _pelvisForward(knee(tL2)), u / (tL2 - tTo)),
      );
    }
    return (y: groundPelvisY(t), z: 0.10 + _pelvisForward(knee(t)));
  }

  final shoulderWidth = 2 * _shoulderHalf;
  final landingAnkleHalf = p.stanceWidthRatio * shoulderWidth / 2;
  const boxAnkleHalf = _hipHalf * 0.9;

  // The trailing (right) foot is held higher only by what it will descend
  // during the contact asymmetry, so it touches down exactly that much later.
  double trail(double t, Side side) =>
      p.dropFromBox && side == Side.right && t >= tStep ? math.max(0, tIcR - math.max(t, tIcL)) * 2.6 : 0.0;

  // The trailing (right) leg lags the leading one by the contact asymmetry:
  // it holds its contact angle in the air, then follows the same landing
  // profile. The lag fades out before take-off so both feet leave together.
  double kneeOf(double t, Side side) {
    final lag = tIcR - tIcL;
    if (side == Side.left || !p.dropFromBox || lag <= 0 || t < tIcL || t >= tTo) return knee(t);
    final fade = t < tKf ? 1.0 : 1 - _smooth((t - tKf) / (tTo - tKf));
    return knee(math.max(tIcL, t - lag * fade));
  }

  // The pelvis tilts to carry the trailing leg: that hip sits where its own
  // foot height and knee angle put it, instead of the knee folding to reach.
  ({double y, double z}) hipOffset(double t, Side side) {
    if (side == Side.left || !p.dropFromBox || t < tStep) return (y: 0, z: 0);
    final kL = knee(t);
    final kR = kneeOf(t, side);
    return (
      y: trail(t, side) + _legVertical(kR) - _legVertical(kL),
      z: _pelvisForward(kR) - _pelvisForward(kL),
    );
  }

  _V3 ankle(double t, Side side, ({double y, double z}) pel) {
    final sign = side == Side.left ? 1.0 : -1.0;
    final tIc = side == Side.left ? tIcL : tIcR;
    final lift = 0.16 * math.sin(_rad(toe(t, tIc)));
    final floor = _ankleHeight + lift;

    if (!p.dropFromBox) return _V3(sign * landingAnkleHalf, floor, 0);
    if (t < tStep) return _V3(sign * boxAnkleHalf, _boxHeight + floor, _boxZ);

    final x = sign * _lerp(boxAnkleHalf, landingAnkleHalf, _smooth((t - tStep) / (tIcL - tStep)));
    final hangingY = pel.y - _legVertical(knee(t));
    final hangingZ = pel.z - _pelvisForward(knee(t));

    if (t < tIc) {
      // Airborne. The trailing (right) foot is held higher so it lands later.
      final y = math.max(floor, (t < tIcL ? hangingY : _ankleHeight) + trail(t, side));
      return _V3(x, y, t < tIcL ? hangingZ : 0);
    }
    if (t < tTo) return _V3(x, floor, 0);
    if (t < tL2) return _V3(x, math.max(floor, hangingY), hangingZ);
    return _V3(x, floor, 0.10);
  }

  final frontalFrames = <PoseFrame>[];
  final sagittalFrames = <PoseFrame>[];
  final contactFrame = <Side, int>{};

  for (var f = 0; f < n; f++) {
    final t = f / _fps;
    final pel = pelvis(t);
    final pelvisCentre = _V3(0, pel.y, pel.z);
    final tau = _rad(trunk(t));
    final lam = _rad(lateral(t));
    final up = _V3(math.sin(lam), math.cos(tau) * math.cos(lam), math.sin(tau));
    final shoulderMid = pelvisCentre + up * _torso;
    final head = shoulderMid + up * 0.22 + const _V3(0, 0, 0.03);

    final pts = List<_V3>.filled(landmarkCount, const _V3(0, 0, 0));
    void set(PoseLandmark l, _V3 v) => pts[l.index] = v;

    // Head.
    set(PoseLandmark.nose, head + const _V3(0, -0.01, 0.10));
    set(PoseLandmark.leftEyeInner, head + const _V3(0.015, 0.025, 0.085));
    set(PoseLandmark.leftEye, head + const _V3(0.032, 0.025, 0.085));
    set(PoseLandmark.leftEyeOuter, head + const _V3(0.048, 0.025, 0.08));
    set(PoseLandmark.rightEyeInner, head + const _V3(-0.015, 0.025, 0.085));
    set(PoseLandmark.rightEye, head + const _V3(-0.032, 0.025, 0.085));
    set(PoseLandmark.rightEyeOuter, head + const _V3(-0.048, 0.025, 0.08));
    set(PoseLandmark.leftEar, head + const _V3(0.075, 0, 0));
    set(PoseLandmark.rightEar, head + const _V3(-0.075, 0, 0));
    set(PoseLandmark.mouthLeft, head + const _V3(0.025, -0.045, 0.085));
    set(PoseLandmark.mouthRight, head + const _V3(-0.025, -0.045, 0.085));

    final sigma = _rad(armSwing(t));
    for (final side in Side.values) {
      final sign = side == Side.left ? 1.0 : -1.0;
      final left = side == Side.left;

      // Upper limb.
      final shoulder =
          shoulderMid + _V3(sign * _shoulderHalf * math.cos(lam), -sign * _shoulderHalf * math.sin(lam), 0);
      final elbow = shoulder + _V3(sign * 0.03, -0.28 * math.cos(sigma), 0.28 * math.sin(sigma));
      final fore = sigma + _rad(20);
      final wrist = elbow + _V3(0, -0.26 * math.cos(fore), 0.26 * math.sin(fore));
      final hand = _V3(0, -math.cos(fore), math.sin(fore));
      set(left ? PoseLandmark.leftShoulder : PoseLandmark.rightShoulder, shoulder);
      set(left ? PoseLandmark.leftElbow : PoseLandmark.rightElbow, elbow);
      set(left ? PoseLandmark.leftWrist : PoseLandmark.rightWrist, wrist);
      set(
        left ? PoseLandmark.leftPinky : PoseLandmark.rightPinky,
        wrist + hand * 0.07 + _V3(sign * 0.02, 0, 0),
      );
      set(
        left ? PoseLandmark.leftIndex : PoseLandmark.rightIndex,
        wrist + hand * 0.08 + _V3(-sign * 0.01, 0, 0),
      );
      set(
        left ? PoseLandmark.leftThumb : PoseLandmark.rightThumb,
        wrist + hand * 0.04 + _V3(-sign * 0.03, 0, 0),
      );

      // Lower limb.
      final tilt = hipOffset(t, side);
      final hip = pelvisCentre + _V3(sign * _hipHalf, tilt.y, tilt.z);
      final ank = ankle(t, side, pel);
      var kneePt = _kneeIk(hip, ank);
      final above = hip.y - kneePt.y;
      final below = kneePt.y - ank.y;
      if (above > 0 && below > 0) {
        // Valgus: shift the knee medially so the frontal thigh-shank angle
        // approximates the commanded value (small-angle geometry).
        final v = _rad(valgus(t) * (left ? 1.0 : 0.85));
        final shift = v / (1 / above + 1 / below);
        kneePt = kneePt + _V3(-sign * shift, 0, 0);
      }
      set(side.hip, hip);
      set(side.knee, kneePt);
      set(side.ankle, ank);

      // Ground truth: first frame this foot is on the floor after the drop.
      final onFloor =
          ank.y <= _ankleHeight + 0.16 * math.sin(_rad(toe(t, side == Side.left ? tIcL : tIcR))) + 1e-9;
      if (p.dropFromBox && t > tStep && onFloor) contactFrame.putIfAbsent(side, () => f);

      // Foot: heel-to-toe direction from progression (toe-out) and toe angle.
      final tIc = left ? tIcL : tIcR;
      final pitch = _rad(toe(t, tIc));
      final prog = _rad(p.footProgressionDeg);
      final dir = _V3(
        sign * math.sin(prog) * math.cos(pitch),
        -math.sin(pitch),
        math.cos(prog) * math.cos(pitch),
      );
      set(side.heel, ank - dir * 0.06 + const _V3(0, -0.05, 0));
      set(side.footIndex, ank + dir * 0.16 + const _V3(0, -0.05, 0));
    }

    frontalFrames.add(_project(pts, f, CameraView.frontal, p, rng));
    sagittalFrames.add(_project(pts, f, CameraView.sagittal, p, rng));
  }

  LandmarkSequence seq(CameraView v, List<PoseFrame> frames) => LandmarkSequence(
    view: v,
    fps: _fps,
    imageWidth: _imageWidth,
    imageHeight: _imageHeight,
    frames: frames,
  );

  return SyntheticTrial(
    PoseData(
      frontal: seq(CameraView.frontal, frontalFrames),
      sagittal: p.twoView ? seq(CameraView.sagittal, sagittalFrames) : null,
    ),
    DvjGroundTruth(icFrameLeft: contactFrame[Side.left], icFrameRight: contactFrame[Side.right]),
  );
}

/// Orthographic projection to normalised image coordinates, with jitter and
/// visibility. Front camera: athlete's left appears on image right. Side
/// camera: on the athlete's right, direction of travel to image right.
PoseFrame _project(List<_V3> pts, int frame, CameraView view, DvjParams p, SeededRandom rng) {
  final out = <Landmark>[];
  for (var i = 0; i < landmarkCount; i++) {
    final v = pts[i];
    final l = PoseLandmark.values[i];
    final dropout = p.dropouts.where(
      (d) =>
          d.landmarks.contains(l) &&
          frame >= d.startFrame &&
          frame <= d.endFrame &&
          (d.view == null || d.view == view),
    );
    final dropped = dropout.isNotEmpty;
    final jitter = p.noise * (dropped ? 6 : 1);

    final x = view == CameraView.frontal
        ? 0.5 + v.x / (_mpp * _imageWidth)
        : 0.40 + v.z / (_mpp * _imageWidth);
    final y = 0.93 - v.y / (_mpp * _imageHeight);
    final z = view == CameraView.frontal ? -v.z / (_mpp * _imageWidth) : v.x / (_mpp * _imageWidth);

    final farSide = view == CameraView.sagittal && l.name.startsWith('left');
    final isHead = i <= PoseLandmark.mouthRight.index;
    var visibility = (isHead ? 0.99 : (farSide ? 0.88 : 0.97)) + (rng.next() - 0.5) * 0.03;
    if (dropped) visibility = dropout.first.level + (rng.next() - 0.5) * 0.1;

    out.add(
      Landmark(
        x + rng.gaussian() * jitter,
        y + rng.gaussian() * jitter * _imageWidth / _imageHeight,
        z,
        visibility.clamp(0.0, 1.0),
      ),
    );
  }
  return PoseFrame(out);
}
