import 'dart:io';
import 'dart:typed_data';

import 'package:acl_screening/pipeline/model/booster.dart';
import 'package:acl_screening/pipeline/model/errors.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden_io.dart';

/// The Dart evaluator + TreeSHAP (app/lib/pipeline/model/, D-022) against
/// xgboost on synthetic golden vectors (ml/tests/data/make_model_golden.py).
/// Leaf reached in every tree: exact. Raw score: <= 1e-6 (bit-equal expected,
/// the max delta is printed). Attributions: <= 1e-5 each.
const modelGoldenDir = '../ml/tests/data/model_golden';

Booster loadShipped() => Booster.fromJson(
  readJson('../shared/model_v1c_d.json'),
  sha256Line: File('../shared/model_v1c_d.json.sha256').readAsStringSync(),
  less: loadLessConfig(),
);

Map<String, double> rowOf(Booster b, Map<String, Object?> c) {
  final row = c['row']! as List<Object?>;
  return {for (var i = 0; i < b.featureNames.length; i++) b.featureNames[i]: numNN(row[i])};
}

void main() {
  final maxDelta = <String, double>{};
  void track(String k, double d) => maxDelta[k] = d > (maxDelta[k] ?? 0) ? d : maxDelta[k] ?? 0;

  tearDownAll(() {
    // ignore: avoid_print
    print('model goldens, max |xgboost - Dart|: $maxDelta');
  });

  final sources = {
    'shipped': loadShipped,
    'synthetic': () => Booster.fromJson(
      readJson('$modelGoldenDir/synthetic.json.gz')['model_json']! as Map<String, Object?>,
      sha256Line: '${'0' * 64}  synthetic',
      less: loadLessConfig(),
    ),
  };
  for (final MapEntry(key: name, value: load) in sources.entries) {
    group('$name.json.gz', () {
      final booster = load();
      final doc = readJson('$modelGoldenDir/$name.json.gz');
      final cases = (doc['cases']! as List<Object?>).cast<Map<String, Object?>>();
      final clip = (doc['clip']! as List<Object?>).cast<num>();

      test('clip range equals the evaluation (cv.CLIP) and the xgboost version', () {
        expect(clip, [0, loadLessConfig().maxScore]);
        expect(booster.xgboostVersion.join('.'), doc['xgboost']);
      });

      for (final c in cases) {
        test(c['name']! as String, () {
          final row = rowOf(booster, c);
          if (c['rejected']! as bool) {
            expect(() => booster.evaluate(row), throwsA(isA<ModelError>()));
            return;
          }
          final r = booster.evaluate(row);
          final leaves = (c['leaves']! as List<Object?>).cast<int>();
          expect(r.leaves, leaves, reason: 'leaf reached per tree');
          final raw = numNN(c['raw']);
          track('$name raw', (r.rawScore - raw).abs());
          expect(r.rawScore, closeTo(raw, 1e-6));
          expect(r.estimate, closeTo(numNN(c['estimate']), 1e-6));
          expect(r.clipped, r.estimate != r.rawScore);
          final contribs = [for (final v in c['contribs']! as List<Object?>) numNN(v)];
          final dart = [...r.attributions.values, r.baseValue];
          for (var i = 0; i < contribs.length; i++) {
            track('$name contrib', (dart[i] - contribs[i]).abs());
            expect(dart[i], closeTo(contribs[i], 1e-5), reason: 'contribution $i');
          }
          track('$name additivity', (dart.reduce((a, b) => a + b) - r.rawScore).abs());
        });
      }
    });
  }

  test('without the float32 cast the trap rows reach different leaves (the goldens catch it)', () {
    final b = loadShipped();
    final cases = (readJson('$modelGoldenDir/shipped.json.gz')['cases']! as List<Object?>)
        .cast<Map<String, Object?>>()
        .where((c) => (c['name']! as String).contains('0.25ulp'));
    var differ = 0;
    for (final c in cases) {
      final row = rowOf(b, c);
      // A double-precision walk: what a port without the cast would do.
      final wide = [for (final n in b.featureNames) row[n]!];
      final leaves = [
        for (final t in b.trees)
          () {
            var n = 0;
            while (!t.isLeaf(n)) {
              final v = wide[t.split[n]];
              n = v.isNaN
                  ? (t.defaultLeft[n] == 1 ? t.left[n] : t.right[n])
                  : (v < t.condition[n] ? t.left[n] : t.right[n]);
            }
            return n;
          }(),
      ];
      if (!_eq(leaves, (c['leaves']! as List<Object?>).cast<int>())) differ++;
    }
    expect(cases, isNotEmpty);
    expect(differ, greaterThan(0));
  });

  test('a row with a missing, extra or renamed column is refused', () {
    final b = loadShipped();
    final row = {for (final n in b.featureNames) n: 1.0};
    expect(() => b.evaluate({...row}..remove('n_measured')), throwsA(isA<ModelError>()));
    expect(() => b.evaluate({...row, 'y': 3.0}), throwsA(isA<ModelError>()));
    expect(
      () => b.evaluate(
        {...row}
          ..remove('item1')
          ..['subject_id'] = 1.0,
      ),
      throwsA(isA<ModelError>()),
    );
  });

  test('the input cast is float32', () {
    final b = loadShipped();
    final x = b.input({for (final n in b.featureNames) n: 0.1});
    expect(x, isA<Float32List>());
    expect(x.first, isNot(0.1));
  });
}

bool _eq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
