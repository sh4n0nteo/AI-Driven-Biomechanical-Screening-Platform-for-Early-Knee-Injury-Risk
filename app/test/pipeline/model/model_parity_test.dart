import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../golden_io.dart';
import 'golden_test.dart' show loadShipped;

/// Real-data parity (local only; CI has no data, D-022): the Dart evaluator +
/// TreeSHAP on every stored feature row of all three landmark sources, against
/// xgboost's outputs from ml/spikes/2026-10-18-model-v1c-aligned/export_v1c.py (make_reference.py).
///
///   cd app && ACLSCREEN_DATA_ROOT=... flutter test test/pipeline/model/model_parity_test.dart
///
/// Skipped when ACLSCREEN_DATA_ROOT is unset or the model_parity files are missing.
void main() {
  final root = Platform.environment['ACLSCREEN_DATA_ROOT'];
  final dir = root == null ? null : '$root/processed/model_parity_v1c';
  final skip = dir == null || !Directory(dir).existsSync()
      ? 'ACLSCREEN_DATA_ROOT not set or no model_parity_v1c files (run export_v1c.py)'
      : null;

  // GPU = the app's default delegate (headline); CPU = v1b's training rows; python = v1's landmarks.
  for (final source in ['browser_gpu', 'browser_cpu', 'python']) {
    test('$source: every leaf, raw score and attribution equals xgboost', () {
      final b = loadShipped();
      final doc = readJson('$dir/$source.json.gz');
      expect(doc['model_sha256'], b.modelSha256, reason: 'reference made with another model file');
      final rows = (doc['rows']! as List<Object?>).cast<Map<String, Object?>>();
      var leafMismatches = 0, maxRaw = 0.0, maxContrib = 0.0, maxAdd = 0.0;
      var appRows = 0, appMaxRaw = 0.0;
      for (final r in rows) {
        final values = r['row']! as List<Object?>;
        final e = b.evaluate({
          for (var i = 0; i < b.featureNames.length; i++) b.featureNames[i]: numNN(values[i]),
        });
        final leaves = (r['leaves']! as List<Object?>).cast<int>();
        for (var t = 0; t < leaves.length; t++) {
          if (e.leaves[t] != leaves[t]) leafMismatches++;
        }
        final dRaw = (e.rawScore - numNN(r['raw'])).abs();
        maxRaw = dRaw > maxRaw ? dRaw : maxRaw;
        expect(e.estimate, closeTo(numNN(r['estimate']), 1e-6));
        final contribs = [for (final v in r['contribs']! as List<Object?>) numNN(v)];
        final dart = [...e.attributions.values, e.baseValue];
        for (var i = 0; i < contribs.length; i++) {
          final d = (dart[i] - contribs[i]).abs();
          maxContrib = d > maxContrib ? d : maxContrib;
        }
        final add = (dart.reduce((a, c) => a + c) - e.rawScore).abs();
        maxAdd = add > maxAdd ? add : maxAdd;
        if (r['app_row']! as bool) {
          appRows++;
          appMaxRaw = dRaw > appMaxRaw ? dRaw : appMaxRaw;
        }
      }
      // ignore: avoid_print
      print(
        '$source: ${rows.length} rows ($appRows two_view included), leaf mismatches $leafMismatches, '
        'max |raw delta| $maxRaw (app rows $appMaxRaw), max |contrib delta| $maxContrib, '
        'max additivity $maxAdd',
      );
      expect(leafMismatches, 0);
      expect(maxRaw, lessThanOrEqualTo(1e-6));
      expect(maxContrib, lessThanOrEqualTo(1e-5));
    }, skip: skip);
  }
}
