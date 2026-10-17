import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'golden_io.dart';
import 'stages.dart';

/// Real-data parity (local only; CI has no data): the Dart pipeline on every
/// OpenCap trial's STORED landmarks against Python's stage outputs and against
/// the stored feature-matrix rows model v1 / v1b were trained and evaluated
/// on. Inputs: ml/spikes/2026-10-16-dart-parity/make_parity.py.
///
///   cd app && ACLSCREEN_DATA_ROOT=... flutter test test/pipeline/parity_test.dart
///
/// Skipped when ACLSCREEN_DATA_ROOT is unset or the parity files are missing.
void main() {
  final root = Platform.environment['ACLSCREEN_DATA_ROOT'];
  final dir = root == null ? null : '$root/processed/pipeline_parity';
  final skip = dir == null || !Directory(dir).existsSync()
      ? 'ACLSCREEN_DATA_ROOT not set or no pipeline_parity files (run make_parity.py)'
      : null;
  final cfg = loadPipelineConfig();
  final less = loadLessConfig();

  // The app ships GPU (headline), falls back to CPU (v1b's training data); python = model v1.
  for (final source in ['browser_gpu', 'browser_cpu', 'python']) {
    test('$source: Dart feature rows equal the stored matrices, every stage equals Python', () {
      final index = (readAny('$dir/$source/index.json')! as List<Object?>).cast<String>();
      final stage = Deltas();
      final headline = Deltas();
      final diverging = <String>[];
      for (final name in index) {
        final doc = readJson('$dir/$source/$name.json.gz');
        final input = doc['input']! as Map<String, Object?>;
        final before = headline.failures.length;
        final first = compareTrial(name, input, doc['stages']! as Map<String, Object?>, stage, cfg, less);
        // Headline: the Dart row against the stored matrix row.
        final t = runTrial(input, cfg, less);
        final stored = doc['stored']! as Map<String, Object?>;
        for (final view in ['two_view', 'single_view']) {
          final s = stored[view]! as Map<String, Object?>;
          final r = t.views[view]!;
          if (r.featureRow == null) {
            headline.failures.add('$name $view: excluded in Dart (${r.error}) but has a stored row');
            continue;
          }
          final want = (s['feature_row']! as List<Object?>).cast<List<Object?>>();
          headline.exact('stored rows', '$name $view columns', [
            for (final c in want) c[0],
          ], r.featureRow!.keys.toList());
          for (final c in want) {
            headline.num('stored rows', '$name $view ${c[0]}', num_(c[1]), r.featureRow![c[0]], featureTol);
          }
          headline.exact('stored rows', '$name $view included', s['included'], r.included);
        }
        if (first != null || headline.failures.length > before) {
          diverging.add('$name (first stage: ${first ?? 'stored row'})');
        }
      }
      // ignore: avoid_print
      print(
        '$source, ${index.length} trials: max |Python - Dart| per stage\n${stage.report()}\n${headline.report()}\n'
        'diverging trials: ${diverging.isEmpty ? 'none' : diverging.join(', ')}',
      );
      expect(index, hasLength(54));
      expect(diverging, isEmpty, reason: [...stage.failures, ...headline.failures].take(40).join('\n'));
    }, skip: skip);
  }
}
