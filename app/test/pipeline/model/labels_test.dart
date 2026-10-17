import 'dart:io';

import 'package:acl_screening/pipeline/model/labels.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every model input column has exactly one observation-only label (D-022,
/// CLAUDE.md non-negotiable 2).
void main() {
  test('labels cover feature_dictionary.csv exactly, in its order', () {
    final csv = File('../ml/spikes/2026-10-15-model-v1/feature_dictionary.csv').readAsLinesSync();
    final names = [
      for (final l in csv.skip(1))
        if (l.isNotEmpty) l.split(',').first,
    ];
    expect(featureLabels.keys.toList(), names);
    expect(featureLabels.values.every((v) => v.trim().isNotEmpty), isTrue);
    expect(featureLabels.values.toSet().length, names.length, reason: 'labels must be distinct');
  });

  test('observation wording only: no causal, injury or judgement words', () {
    final banned = RegExp(
      r'injur|risk|predict|diagnos|caus|because|leads? to|danger|unsafe|harm|abnormal|healthy|'
      r'\b(safe|bad|good|poor|should|will)\b',
      caseSensitive: false,
    );
    final hits = [
      for (final e in featureLabels.entries)
        if (banned.hasMatch(e.value)) '${e.key}: ${e.value}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
