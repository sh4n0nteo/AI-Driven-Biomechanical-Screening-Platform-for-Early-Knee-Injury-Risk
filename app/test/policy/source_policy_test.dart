import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source-level guards for the hard rules. They scan lib/ as text, so they
/// catch strings, comments and identifiers alike.
void main() {
  final dartFiles = Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList();

  // Web shell files ship with the build, so they are audited too.
  final webFiles = Directory('web')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.html') || f.path.endsWith('.js') || f.path.endsWith('.json'))
      .toList();

  List<String> scan(List<File> files, RegExp pattern) => [
    for (final f in files)
      for (final (i, line) in f.readAsLinesSync().indexed)
        if (pattern.hasMatch(line)) '${f.path}:${i + 1}: ${line.trim()}',
  ];

  test('lib/ contains at least one Dart file (guards against a vacuous pass)', () {
    expect(dartFiles, isNotEmpty);
  });

  test('rule 2: no over-claiming vocabulary anywhere in lib/', () {
    final banned = RegExp(r'predict|diagnos|will get injured|injury probability', caseSensitive: false);
    final hits = scan([...dartFiles, ...webFiles], banned);
    expect(hits, isEmpty, reason: 'Banned wording found:\n${hits.join('\n')}');
  });

  test('the classifier cut-off is never described as not hand-picked', () {
    // It is selected on validation data; see decisionThreshold.
    final hits = scan(dartFiles, RegExp(r'hand-?picked', caseSensitive: false));
    expect(hits, isEmpty, reason: 'Wording found:\n${hits.join('\n')}');
  });

  test('rule 5: no browser storage or persistence APIs referenced', () {
    final storage = RegExp(
      r'localStorage|sessionStorage|indexedDB|IDBFactory|document\.cookie|\.cookie\b|'
      r'shared_preferences|SharedPreferences|package:hive|caches\.open|CacheStorage|'
      r'serviceWorker|openDatabase',
      caseSensitive: false,
    );
    final hits = scan([...dartFiles, ...webFiles], storage);
    expect(hits, isEmpty, reason: 'Storage API referenced:\n${hits.join('\n')}');
  });

  test('rule 1: no remote URLs or runtime font fetching in shipped code', () {
    final remote = RegExp(r'https?://|google_fonts|GoogleFonts|fonts\.gstatic|unpkg|jsdelivr|cdnjs');
    final hits = scan([...dartFiles, ...webFiles], remote);
    expect(hits, isEmpty, reason: 'Remote reference found:\n${hits.join('\n')}');
  });

  test('rule 7: copy lives in strings.dart (no Text widgets with inline prose)', () {
    // Flags Text('Some words ...') literals outside l10n/. Technical specimen
    // labels in the gallery are data identifiers and use single words.
    final inlineProse = RegExp(r"""Text\(\s*'[A-Z][a-z]+ [a-z]""");
    final files = dartFiles.where(
      (f) => !f.path.contains('${Platform.pathSeparator}l10n${Platform.pathSeparator}'),
    );
    final hits = scan(files.toList(), inlineProse);
    expect(hits, isEmpty, reason: 'Inline prose found:\n${hits.join('\n')}');
  });

  test('domain layer is pure Dart (no Flutter imports)', () {
    final domain = dartFiles.where(
      (f) => f.path.contains('${Platform.pathSeparator}domain${Platform.pathSeparator}'),
    );
    final hits = scan(domain.toList(), RegExp(r"import 'package:flutter|import 'dart:ui"));
    expect(hits, isEmpty, reason: 'Flutter import in domain/:\n${hits.join('\n')}');
  });

  test('LESS threshold is defined once (no hard-coded cut-off elsewhere)', () {
    final hardCoded = RegExp(r'(score|less\w*)\s*(>=|>|<|<=)\s*\d', caseSensitive: false);
    final files = dartFiles.where((f) => !f.path.endsWith('screening_config.dart')).toList();
    final hits = scan(files, hardCoded);
    expect(hits, isEmpty, reason: 'Possible hard-coded LESS cut-off:\n${hits.join('\n')}');
  });
}
