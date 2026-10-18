import 'dart:io';

import 'package:acl_screening/pipeline/features/matrix.dart';
import 'package:flutter_test/flutter_test.dart';

/// Guards for the real pipeline (app/lib/pipeline/, D-021): pure Dart, a port
/// of the Python training path that never borrows app/lib/domain's logic, and
/// the model's input columns in the order the model was trained on.
void main() {
  final pipeline = Directory(
    'lib/pipeline',
  ).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList();
  final sep = Platform.pathSeparator;
  // pose/ (the browser pose runtime, D-019) predates the port and already uses
  // package:web and domain/pose_delegate.dart; real_pipeline.dart composes the
  // port into the app's ScreeningPipeline (D-027), so it maps onto domain
  // types by design. Everything else is the port.
  final port = pipeline
      .where(
        (f) =>
            (!f.path.contains('${sep}pose$sep') ||
                f.path.endsWith('${sep}preprocess.dart') ||
                f.path.endsWith('${sep}browser.dart')) &&
            !f.path.endsWith('${sep}real_pipeline.dart'),
      )
      .toList();

  List<String> imports(List<File> files, RegExp pattern) => [
    for (final f in files)
      for (final (i, line) in f.readAsLinesSync().indexed)
        if (line.startsWith('import ') && pattern.hasMatch(line)) '${f.path}:${i + 1}: $line',
  ];

  test('the port has files (guards against a vacuous pass)', () {
    expect(port.length, greaterThanOrEqualTo(13));
  });

  test('lib/pipeline/ is pure Dart: no Flutter imports', () {
    final hits = imports(pipeline, RegExp(r'package:flutter|dart:ui'));
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the port imports neither app/lib/domain nor package:web', () {
    final hits = imports(port, RegExp(r'domain/|package:acl_screening/domain|package:web|dart:js'));
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('feature columns are the model input order (feature_dictionary.csv)', () {
    final csv = File('../ml/spikes/2026-10-15-model-v1/feature_dictionary.csv').readAsLinesSync();
    final names = [
      for (final l in csv.skip(1))
        if (l.isNotEmpty) l.split(',').first,
    ];
    expect(features, names);
    // The LESS items each column feeds drive single-view masking: they must match too.
    final items = [
      for (final l in csv.skip(1))
        if (l.isNotEmpty) l.split(',')[3],
    ];
    expect([for (final c in features) columns[c]!.join(' ')], items);
  });
}
