/// Port of ml/src/aclscreen/kinematics/sources.py, BlazePose sources only
/// (two_view, single_view; the mocap reference stays in Python).
///
/// Every builder returns a [LandingAngles] on the VIDEO frame axis (frame =
/// container pts). NaN = not measured at that frame. Series are keyed by the
/// participant's ANATOMICAL side (_L / _R): from the BlazePose index (odd =
/// left), never from the camera. The lateral camera's near side comes from
/// the capture setup (opencap_cameras.csv `side` in the dataset); in the
/// frontal camera the participant's right is image LEFT.
///
/// two_view: frontal camera for frontal-plane measures (pixels); the lateral
/// camera's NEAR leg for sagittal measures (pixels); far-leg sagittal = NaN.
/// single_view: frontal camera only; sagittal from WORLD landmarks (D-012).
/// Frontal measures take the foot point as mid(ankle, foot index), never the
/// heel (not gated in the frontal view, D-009); foot rotation from world
/// landmarks ankle -> foot index.
///
/// Not ported: knee_flexion_foreshortening_{L,R} (single_view's port of the
/// app's FrontalKneeFlexionEstimator). No downstream stage reads it, and D-012
/// retires that method.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../pose/browser.dart';
import '../pose/preprocess.dart';
import 'geometry.dart' as g;

const bp = {
  'shoulder': {'L': 11, 'R': 12},
  'hip': {'L': 23, 'R': 24},
  'knee': {'L': 25, 'R': 26},
  'ankle': {'L': 27, 'R': 28},
  'heel': {'L': 29, 'R': 30},
  'foot_index': {'L': 31, 'R': 32},
};
const sideWord = {'left': 'L', 'right': 'R'};

/// Frontal camera facing the participant: participant's right = image -x.
final frontalImageRight = Float64List.fromList([-1.0, 0.0]);

/// BlazePose world: x = image right, y = image DOWN, z = depth (smaller =
/// closer). Frontal camera, participant facing it: forward = -z, right = -x,
/// up = -y.
final worldUp = Float64List.fromList([0.0, -1.0, 0.0]);
final worldForward = Float64List.fromList([0.0, 0.0, -1.0]);
final worldRight = Float64List.fromList([-1.0, 0.0, 0.0]);

class LandingAngles {
  LandingAngles(this.source, this.frame, this.fps, this.series);

  final String source;
  final List<int> frame;
  final double fps;
  final Map<String, Float64List> series;

  Float64List operator [](String name) => series[name]!;
}

// ---------------------------------------------------------------- BlazePose helpers

/// Landmark i in pixels, image y DOWN.
g.Pts px(Preprocessed df, int i, double width, double height) => g.toPixels(
  [
    for (final r in df.coords) Float64List.fromList([r[lmCol(i, 0)], r[lmCol(i, 1)]]),
  ],
  width,
  height,
);

g.Pts world(Preprocessed df, int i) => [
  for (final r in df.coords) Float64List.fromList([r[wlmCol(i, 0)], r[wlmCol(i, 1)], r[wlmCol(i, 2)]]),
];

g.Pts _mid(g.Pts a, g.Pts b) => [
  for (var f = 0; f < a.length; f++)
    Float64List.fromList([for (var i = 0; i < a[f].length; i++) (a[f][i] + b[f][i]) / 2.0]),
];

Float64List _nanLike(int n) => Float64List(n)..fillRange(0, n, double.nan);

/// Frontal-plane measures from the frontal camera (pixels -> anatomical frontal coords).
Map<String, Float64List> frontalFromImage(Preprocessed df, double width, double height) {
  g.Pts fc(int i) => g.frontalCoords(px(df, i, width, height), frontalImageRight, g.imageUp);
  final p = {
    for (final k in bp.keys)
      if (k != 'heel') k: {for (final s in g.sides) s: fc(bp[k]![s]!)},
  };
  final out = <String, Float64List>{};
  for (final s in g.sides) {
    final foot = _mid(p['ankle']![s]!, p['foot_index']![s]!);
    out['fppa_$s'] = g.fppa(p['hip']![s]!, p['knee']![s]!, p['ankle']![s]!, s);
    out['knee_medial_offset_$s'] = g.kneeMedialOffset(
      p['hip']![s]!,
      p['knee']![s]!,
      foot,
      p['hip']!['L']!,
      p['hip']!['R']!,
      s,
    );
    out['foot_rotation_$s'] = g.footRotation(
      world(df, bp['ankle']![s]!),
      world(df, bp['foot_index']![s]!),
      worldForward,
      worldRight,
      s,
    );
  }
  out['kasr'] = g.kasr(p['knee']!['L']!, p['knee']!['R']!, p['ankle']!['L']!, p['ankle']!['R']!);
  out['stance_width'] = g.stanceWidth(
    p['ankle']!['L']!,
    p['ankle']!['R']!,
    p['shoulder']!['L']!,
    p['shoulder']!['R']!,
  );
  out['trunk_lean'] = g.lateralTrunkLean(
    _mid(p['hip']!['L']!, p['hip']!['R']!),
    _mid(p['shoulder']!['L']!, p['shoulder']!['R']!),
  );
  return out;
}

// ---------------------------------------------------------------- two_view

/// Participant's forward direction in the lateral camera's image: a camera on
/// the participant's RIGHT sees forward toward image +x, on their LEFT -x.
Float64List lateralForward(String nearSide) =>
    nearSide == 'right' ? Float64List.fromList([1.0, 0.0]) : Float64List.fromList([-1.0, 0.0]);

/// frontal / lateral: preprocessed landmarks of the same trial (same pts axis).
LandingAngles twoView(
  Preprocessed frontal,
  Preprocessed lateral,
  String nearSide,
  double width,
  double height,
  double fps,
) {
  if (frontal.frame.length != lateral.frame.length ||
      [for (var i = 0; i < frontal.length; i++) frontal.frame[i] == lateral.frame[i]].contains(false)) {
    throw ArgumentError('Frontal and lateral cameras are not on the same frame axis');
  }
  final n = frontal.length;
  final out = frontalFromImage(frontal, width, height);
  final near = sideWord[nearSide];
  final shMid = _mid(px(lateral, 11, width, height), px(lateral, 12, width, height));
  final hipMid = _mid(px(lateral, 23, width, height), px(lateral, 24, width, height));
  for (final s in g.sides) {
    if (s != near) {
      out['knee_flexion_$s'] = out['hip_flexion_$s'] = _nanLike(n);
      continue;
    }
    final hip = px(lateral, bp['hip']![s]!, width, height);
    final knee = px(lateral, bp['knee']![s]!, width, height);
    final ankle = px(lateral, bp['ankle']![s]!, width, height);
    out['knee_flexion_$s'] = g.kneeFlexion(hip, knee, ankle);
    out['hip_flexion_$s'] = g.hipFlexion(shMid, hip, knee);
  }
  out['trunk_flexion'] = g.trunkFlexion(hipMid, shMid, g.imageUp, lateralForward(nearSide));
  return LandingAngles('two_view', frontal.frame, fps, out);
}

// ---------------------------------------------------------------- single_view

LandingAngles singleView(Preprocessed frontal, double width, double height, double fps) {
  final out = frontalFromImage(frontal, width, height);
  final shMid = _mid(world(frontal, 11), world(frontal, 12));
  final hipMid = _mid(world(frontal, 23), world(frontal, 24));
  for (final s in g.sides) {
    final hip = world(frontal, bp['hip']![s]!);
    final knee = world(frontal, bp['knee']![s]!);
    final ankle = world(frontal, bp['ankle']![s]!);
    out['knee_flexion_$s'] = g.kneeFlexion(hip, knee, ankle);
    out['hip_flexion_$s'] = g.hipFlexion(shMid, hip, knee);
  }
  out['trunk_flexion'] = g.trunkFlexion(hipMid, shMid, worldUp, worldForward);
  return LandingAngles('single_view', frontal.frame, fps, out);
}

// ---------------------------------------------------------------- event inputs

/// Ankle height UP in pixels (= -image y; image y grows DOWN): the impact
/// detector's input.
/// Hip-to-ankle distance in pixels per frame (D-032's leg length, same units
/// as [ankleHeightImage]); pixels are isotropic, so this is a length.
Float64List legLengthImage(Preprocessed df, String side, double width, double height) {
  final hip = px(df, bp['hip']![side]!, width, height);
  final ankle = px(df, bp['ankle']![side]!, width, height);
  return Float64List.fromList([
    for (var f = 0; f < hip.length; f++)
      math.sqrt(math.pow(hip[f][0] - ankle[f][0], 2) + math.pow(hip[f][1] - ankle[f][1], 2)),
  ]);
}

Float64List ankleHeightImage(Preprocessed df, String side, double height) =>
    Float64List.fromList([for (final r in df.coords) -r[lmCol(bp['ankle']![side]!, 1)] * height]);
