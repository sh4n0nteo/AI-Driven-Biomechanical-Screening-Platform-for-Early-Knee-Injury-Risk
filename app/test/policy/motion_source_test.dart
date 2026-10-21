import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// D-031 / D-033: every duration and curve that moves something comes from
/// Motion in tokens.dart. The only literals allowed are runtime timing, which
/// is not motion; each is named here with the call it sits in.
void main() {
  const allowed = <(String, String)>[
    // Runtime timeouts.
    ('lib/features/capture/clip_source_web.dart', '.timeout('),
    ('lib/features/report/report_output_web.dart', '.timeout('),
    // The report's print settle and blob-URL revoke.
    ('lib/features/report/report_output_web.dart', 'Future<void>.delayed('),
    ('lib/features/report/report_output_web.dart', 'Timer('),
    // Video frame timing.
    ('lib/features/results/player.dart', 'Duration(microseconds: (frames * 1e6 / _c.fps)'),
    // Tooltip hover delays (how long before a tooltip opens).
    ('lib/design_system/theme.dart', 'waitDuration:'),
    ('lib/design_system/components/less_item_row.dart', 'waitDuration:'),
    // The mock pipeline's simulated stage times.
    ('lib/data/mock/mock_screening_pipeline.dart', '_delay(Duration('),
    // The processing screen's once-a-second elapsed-time tick, and the
    // expected-run-time arithmetic (D-032).
    ('lib/features/processing/processing_page.dart', 'Timer.periodic('),
    ('lib/features/processing/run_time.dart', 'beforePose + Duration('),
    ('lib/features/processing/run_time.dart', 'poseElapsed < const Duration('),
  ];
  final literal = RegExp(r'\bDuration\(|\bCurves\.');

  test('no duration or curve literal in lib/ outside tokens.dart', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        // Runtime, not UI: pose decode, worker timeouts.
        .where((f) => !f.path.startsWith('lib/pipeline/') && f.path != 'lib/design_system/tokens.dart')
        .toList();
    expect(files, isNotEmpty);
    final hits = [
      for (final f in files)
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (literal.hasMatch(line) && !allowed.any((a) => f.path == a.$1 && line.contains(a.$2)))
            '${f.path}:${i + 1}: ${line.trim()}',
    ];
    expect(
      hits,
      isEmpty,
      reason: 'Use a Motion token (or name the runtime exception here):\n${hits.join('\n')}',
    );
  });

  test('every allowed exception still exists (the list cannot rot)', () {
    for (final (path, call) in allowed) {
      final lines = File(path).readAsLinesSync().where((l) => literal.hasMatch(l) && l.contains(call));
      expect(lines, isNotEmpty, reason: '$path no longer has a $call literal; remove it from the list');
    }
  });
}
