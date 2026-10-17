import 'dart:typed_data';

import 'package:acl_screening/pipeline/kinematics/filtering.dart';
import 'package:acl_screening/pipeline/scipy.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_io.dart';

/// Stage a (D-007): the Butterworth design and filtfilt edge handling, then
/// the CubicSpline used for gap fill, against Python's own output.
void main() {
  final cfg = loadPipelineConfig();
  final d = Deltas();

  tearDownAll(() {
    // ignore: avoid_print
    print('filter / spline goldens:\n${d.report()}');
  });

  group('filter.json', () {
    final g = readJson('$goldenDir/filter.json.gz');

    test('derived constants', () {
      expect(cfg.butterworthPadlen, g['padlen']);
      d.num(
        'filter.correction_factor',
        '',
        numNN(g['correction_factor']),
        cfg.butterworthCorrectionFactor,
        1e-15,
      );
    });

    test('design: cutoff, b, a, zi at every fps', () {
      for (final des in (g['designs']! as List<Object?>).cast<Map<String, Object?>>()) {
        final fs = numNN(des['fs']);
        d.num(
          'filter.design_cutoff',
          'fs $fs',
          numNN(des['design_cutoff_hz']),
          cfg.butterworthDesignCutoffHzAt(fs),
          1e-12,
        );
        final (b, a) = butterworthCoefficients(fs, cfg);
        d.list('filter.b_a', 'b fs $fs', vec(des['b']), b, 1e-14);
        d.list('filter.b_a', 'a fs $fs', vec(des['a']), a, 1e-14);
        d.list('filter.zi', 'fs $fs', vec(des['zi']), lfilterZi(b, a), 1e-14);
      }
      expect(d.failures, isEmpty, reason: d.failures.take(20).join('\n'));
    });

    test('lowpassFiltfilt on random, step and ramp signals just above padlen', () {
      for (final s in (g['signals']! as List<Object?>).cast<Map<String, Object?>>()) {
        final x = vec(s['x']);
        final y = lowpassFiltfilt(
          [
            for (final v in x) Float64List.fromList([v]),
          ],
          numNN(s['fs']),
          cfg,
        );
        d.list('filter.filtfilt', '${s['kind']} n ${x.length} fs ${s['fs']}', vec(s['y']), [
          for (final r in y) r[0],
        ], 1e-9);
      }
      expect(d.failures, isEmpty, reason: d.failures.take(20).join('\n'));
    });

    test('signals of <= padlen samples are refused, as in Python', () {
      for (final n in (g['too_short_raises']! as List<Object?>).cast<int>()) {
        expect(() => lowpassFiltfilt(List.generate(n, (_) => Float64List(1)), 60, cfg), throwsArgumentError);
      }
    });
  });

  test('spline.json: CubicSpline not-a-knot, n = 2, 3, 4 and more knots', () {
    final g = readJson('$goldenDir/spline.json.gz');
    for (final c in (g['cases']! as List<Object?>).cast<Map<String, Object?>>()) {
      final x = vec(c['x']);
      final s = CubicSpline(x, mat(c['y']));
      final t = vec(c['t']);
      final want = mat(c['values']);
      for (var i = 0; i < t.length; i++) {
        d.list('spline', 'n ${x.length} t ${t[i]}', want[i], s(t[i]), 1e-12);
      }
    }
    expect(d.failures, isEmpty, reason: d.failures.take(20).join('\n'));
  });
}
