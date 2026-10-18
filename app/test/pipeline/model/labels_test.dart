import 'dart:io';

import 'package:acl_screening/l10n/strings.dart';
import 'package:acl_screening/pipeline/model/labels.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every model input column has exactly one observation-only label and its
/// dictionary unit (D-022, CLAUDE.md non-negotiable 2).
void main() {
  final csv = File('../ml/spikes/2026-10-15-model-v1/feature_dictionary.csv').readAsLinesSync();
  final rows = [
    for (final l in csv.skip(1))
      if (l.isNotEmpty) l.split(','),
  ];
  final names = [for (final r in rows) r[0]];

  test('labels cover feature_dictionary.csv exactly, in its order', () {
    const labels = S.featureColumnLabels;
    expect(labels.keys.toList(), names);
    expect(labels.values.every((v) => v.trim().isNotEmpty), isTrue);
    expect(labels.values.toSet().length, names.length, reason: 'labels must be distinct');
  });

  test('units are the dictionary units, in its order', () {
    expect(featureUnits.keys.toList(), names);
    expect(featureUnits.values.toList(), [for (final r in rows) r[1]]);
  });

  test('observation wording only: no causal, injury or judgement words', () {
    final banned = RegExp(
      r'injur|risk|predict|diagnos|caus|because|leads? to|danger|unsafe|harm|abnormal|healthy|'
      r'\b(safe|bad|good|poor|should|will)\b',
      caseSensitive: false,
    );
    final hits = [
      for (final e in S.featureColumnLabels.entries)
        if (banned.hasMatch(e.value)) '${e.key}: ${e.value}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
