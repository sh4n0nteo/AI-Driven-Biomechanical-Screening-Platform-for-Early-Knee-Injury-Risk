// Golden-vector harness for aclscreen.events.detect.app_port (T13b events).
//
// Runs the app's REAL detectLandingEvents on hand-made cases. Copied into a scratch copy of
// app/test/ by ml/tests/data/make_app_landing_events_golden.py; app/ itself is never
// modified. Reads test/landing_events_golden_cases.json, writes
// test/landing_events_golden_out.json.
//
// Each case holds per-frame series: heel and toe y (normalised, image y DOWN) per leg
// ("hl", "tl", "hr", "tr") and knee flexion in degrees ("kl", "kr"); null = NaN. They become
// a frontal LandmarkSequence (only the heel and foot-index landmarks carry the input; the
// detector reads nothing else) and a KinematicSeries (only knee flexion is read).
import 'dart:convert';
import 'dart:io';

import 'package:acl_screening/domain/capture.dart';
import 'package:acl_screening/domain/kinematics.dart';
import 'package:acl_screening/domain/landing_events.dart';
import 'package:acl_screening/domain/pose.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('landing events golden vectors', () {
    final spec = jsonDecode(File('test/landing_events_golden_cases.json').readAsStringSync()) as Map<String, dynamic>;
    final fps = (spec['fps'] as num).toDouble();
    final width = spec['image_width'] as int;
    final height = spec['image_height'] as int;
    final out = <String, Object?>{};
    for (final MapEntry(key: name, value: c) in (spec['cases'] as Map<String, dynamic>).entries) {
      final input = (c as Map<String, dynamic>)['input'] as Map<String, dynamic>;
      List<double> series(String k) => [
        for (final v in input[k] as List<dynamic>) v == null ? double.nan : (v as num).toDouble(),
      ];
      final hl = series('hl'), tl = series('tl'), hr = series('hr'), tr = series('tr');
      final n = hl.length;
      final frames = [
        for (var f = 0; f < n; f++)
          PoseFrame([
            for (final l in PoseLandmark.values)
              Landmark(0.5, switch (l) {
                PoseLandmark.leftHeel => hl[f],
                PoseLandmark.leftFootIndex => tl[f],
                PoseLandmark.rightHeel => hr[f],
                PoseLandmark.rightFootIndex => tr[f],
                _ => 0.5,
              }, 0, 1),
          ]),
      ];
      final pose = PoseData(
        frontal: LandmarkSequence(
          view: CameraView.frontal,
          fps: fps,
          imageWidth: width,
          imageHeight: height,
          frames: frames,
        ),
      );
      final kinematics = KinematicSeries(
        kneeFlexionLeft: series('kl'),
        kneeFlexionRight: series('kr'),
        fppaLeft: List.filled(n, 0),
        fppaRight: List.filled(n, 0),
        kneeFlexionBasis: MeasurementBasis.measured,
      );
      final e = detectLandingEvents(pose, kinematics);
      out[name] = e == null
          ? null
          : {
              'left_ic': e.left.icFrame,
              'left_kfmax': e.left.kfmaxFrame,
              'right_ic': e.right.icFrame,
              'right_kfmax': e.right.kfmaxFrame,
            };
    }
    File('test/landing_events_golden_out.json').writeAsStringSync(jsonEncode(out));
  });
}
