import 'dart:typed_data';

import 'package:acl_screening/pipeline/errors.dart';
import 'package:acl_screening/pipeline/kinematics/geometry.dart' as g;
import 'package:flutter_test/flutter_test.dart';

import 'golden_io.dart';
import 'stages.dart';

/// The Dart port (app/lib/pipeline/) against the Python oracle on synthetic
/// golden vectors (ml/tests/data/make_pipeline_golden.py, D-007 / D-021).
/// Prints the max |delta| per stage, not just pass / fail.
void main() {
  final cfg = loadPipelineConfig();
  final less = loadLessConfig();
  final d = Deltas();

  tearDownAll(() {
    // ignore: avoid_print
    print('pipeline goldens, max |Python - Dart| per stage:\n${d.report()}');
  });

  group('geometry.json', () {
    final cases = (readJson('$goldenDir/geometry.json.gz')['cases']! as List<Object?>)
        .cast<Map<String, Object?>>();
    for (final c in cases) {
      test('${c['fn']} ${c['dim']}D ${c['variant']}', () {
        final pts = [for (final p in c['pts']! as List<Object?>) mat(p)];
        final ax = c['axes']! as Map<String, Object?>;
        final up = vec(ax['up']), fwd = vec(ax['forward']), right = vec(ax['right']);
        Object call() => switch (c['fn']) {
          'joint_angle' => g.jointAngle(pts[0], pts[1], pts[2]),
          'knee_flexion' => g.kneeFlexion(pts[0], pts[1], pts[2]),
          'hip_flexion' => g.hipFlexion(pts[0], pts[1], pts[2]),
          'signed_angle_from' => g.signedAngleFrom(pts[0], up, fwd),
          'trunk_flexion' => g.trunkFlexion(pts[0], pts[1], up, fwd),
          'foot_angle' => g.footAngle(pts[0], pts[1], up, fwd),
          'frontal_coords' => g.frontalCoords(pts[0], up, fwd),
          'fppa' => g.fppa(pts[0], pts[1], pts[2], 'L'),
          'kasr' => g.kasr(pts[0], pts[1], pts[2], pts[3]),
          'stance_width' => g.stanceWidth(pts[0], pts[1], pts[2], pts[3]),
          'knee_medial_offset' => g.kneeMedialOffset(pts[0], pts[1], pts[2], pts[3], pts[4], 'L'),
          'lateral_trunk_lean' => g.lateralTrunkLean(pts[0], pts[1]),
          'foot_rotation' => g.footRotation(pts[0], pts[1], fwd, right, 'R'),
          _ => throw StateError('unknown ${c['fn']}'),
        };
        if (c['error'] != null) {
          expect(
            call,
            throwsA(isA<DegenerateGeometryError>().having((e) => e.message, 'message', c['error'])),
          );
          return;
        }
        final out = call();
        final want = c['out'];
        if (out is Float64List) {
          d.list('geometry', '${c['fn']}', vec(want), out, angleTol);
        } else {
          final rows = out as List<Float64List>;
          final w = mat(want);
          for (var i = 0; i < w.length; i++) {
            d.list('geometry', '${c['fn']} row $i', w[i], rows[i], angleTol);
          }
        }
        expect(d.failures, isEmpty, reason: d.failures.join('\n'));
      });
    }
  });

  group('synthetic trials', () {
    final names = (readAny('$goldenDir/cases.json')! as List<Object?>).cast<String>();
    for (final name in names) {
      test(name, () {
        final gold = readJson('$goldenDir/$name.json.gz');
        final first = compareTrial(
          name,
          gold['input']! as Map<String, Object?>,
          gold['stages']! as Map<String, Object?>,
          d,
          cfg,
          less,
        );
        expect(first, isNull, reason: 'first diverging stage: $first\n${d.failures.take(30).join('\n')}');
      });
    }
  });
}
