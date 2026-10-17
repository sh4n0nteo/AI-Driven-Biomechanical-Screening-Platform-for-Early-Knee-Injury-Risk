import 'dart:io';
import 'dart:typed_data';

import 'package:acl_screening/pipeline/features/matrix.dart';
import 'package:acl_screening/pipeline/model/booster.dart';
import 'package:acl_screening/pipeline/model/errors.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden_io.dart';
import 'fixtures.dart';
import 'golden_test.dart' show loadShipped;

/// Analytic ground truth on a hand-written booster (one split, known leaves
/// and covers), the refusals, and the shipped file's identity (D-022).
void main() {
  // f0 < 1.0 -> leaf 25 (cover 3), else leaf -4 (cover 1); NaN -> left.
  // Root mean = (25 * 3 - 4 * 1) / 4 = 17.75; base value = 0.5 + 17.75.
  Map<String, Object?> oneSplit({double leftLeaf = 25, double rightLeaf = -4}) => boosterJson([
    treeJson(
      0,
      left: [1, -1, -1],
      right: [2, -1, -1],
      split: [0, 0, 0],
      condition: [1.0, leftLeaf, rightLeaf],
      defaultLeft: [1, 0, 0],
      cover: [4, 3, 1],
    ),
  ]);
  Booster load(Map<String, Object?> json) => Booster.fromJson(json, sha256Line: fakeSha, less: lessFixture());
  Map<String, double> row(double f0) => {for (final f in features) f: f == features.first ? f0 : 0.0};

  test('left leaf: raw above 19 is clipped, and the result says so', () {
    final r = load(oneSplit()).evaluate(row(0));
    expect(r.rawScore, 25.5);
    expect(r.estimate, 19);
    expect(r.clipped, isTrue);
    expect(r.baseValue, 18.25);
    expect(r.attributions[features.first], 7.25);
    expect(r.attributions.values.skip(1).every((v) => v == 0), isTrue);
    expect(r.leaves, [1]);
  });

  test('right leaf: raw below 0 is clipped to 0', () {
    final r = load(oneSplit()).evaluate(row(1.0));
    expect((r.rawScore, r.estimate, r.clipped), (-3.5, 0.0, true));
    expect(r.attributions[features.first], -21.75);
  });

  test('inside [0, 19]: not clipped', () {
    final r = load(oneSplit(leftLeaf: 2, rightLeaf: 4)).evaluate(row(5));
    expect((r.rawScore, r.estimate, r.clipped), (4.5, 4.5, false));
  });

  test('NaN takes default_left; exactly on the threshold goes right', () {
    final b = load(oneSplit());
    expect(b.evaluate(row(double.nan)).leaves, [1]);
    expect(b.evaluate(row(1.0)).leaves, [2]);
  });

  test('float32 trap: a double just below the threshold that rounds onto it goes right', () {
    const below = 1.0 - 1e-9; // < 1.0 as a double; 1.0 in float32
    expect(below < 1.0, isTrue);
    expect((Float32List(1)..[0] = below)[0], 1.0);
    expect(load(oneSplit()).evaluate(row(below)).leaves, [2]);
  });

  test('refuses what it does not support', () {
    Map<String, Object?> learner(Map<String, Object?> j) => j['learner']! as Map<String, Object?>;
    Map<String, Object?> model(Map<String, Object?> j) =>
        (learner(j)['gradient_booster']! as Map<String, Object?>)['model']! as Map<String, Object?>;
    Map<String, Object?> tree0(Map<String, Object?> j) =>
        (model(j)['trees']! as List<Object?>).first! as Map<String, Object?>;
    final cases = <String, void Function(Map<String, Object?>)>{
      'objective': (j) => learner(j)['objective'] = {'name': 'reg:logistic'},
      'feature order': (j) => learner(j)['feature_names'] = features.reversed.toList(),
      'two base scores': (j) =>
          (learner(j)['learner_model_param']! as Map<String, Object?>)['base_score'] = '[1E0,2E0]',
      'categorical split': (j) => tree0(j)['split_type'] = [1, 0, 0],
      'parallel trees': (j) =>
          (model(j)['gbtree_model_param']! as Map<String, Object?>)['num_parallel_tree'] = '2',
      'second target': (j) => model(j)['tree_info'] = [1],
      'array length': (j) => tree0(j)['sum_hessian'] = [4, 3],
    };
    for (final MapEntry(key: name, value: corrupt) in cases.entries) {
      final j = oneSplit();
      corrupt(j);
      expect(() => load(j), throwsA(isA<ModelError>()), reason: name);
    }
    expect(
      () => Booster.fromJson(oneSplit(), sha256Line: 'not a hash', less: lessFixture()),
      throwsA(isA<ModelError>()),
    );
    expect(() => load(oneSplit()).evaluate(row(1e300)), throwsA(isA<ModelError>()), reason: 'float32 inf');
  });

  test('the shipped file: SHA-256 matches its .sha256 file, version and inputs', () {
    final b = loadShipped();
    final digest = sha256.convert(File('../shared/model_v1b_d.json').readAsBytesSync()).toString();
    expect(b.modelSha256, digest);
    expect(File('../models/MODELS.md').readAsStringSync(), contains(digest));
    expect(b.modelVersion, 'model-v1b-d');
    expect(b.featureNames, features);
    expect(b.trees.length, 200);
    expect(loadLessConfig().maxScore, 19);
  });

  test('time per row on the shipped model (Dart VM; Chrome: timing_test.dart)', () {
    final b = loadShipped();
    final row = {for (final f in features) f: 1.0};
    for (var i = 0; i < 50; i++) {
      b.evaluate(row);
    }
    const n = 2000;
    final x = b.input(row);
    var sw = Stopwatch()..start();
    for (var i = 0; i < n; i++) {
      b.rawScore(x);
    }
    final rawUs = sw.elapsedMicroseconds / n;
    sw = Stopwatch()..start();
    for (var i = 0; i < n; i++) {
      b.contributions(x);
    }
    final shapUs = sw.elapsedMicroseconds / n;
    sw = Stopwatch()..start();
    for (var i = 0; i < n; i++) {
      b.evaluate(row);
    }
    final allUs = sw.elapsedMicroseconds / n;
    // ignore: avoid_print
    print(
      'shipped model, Dart VM: raw score ${(rawUs / 1000).toStringAsFixed(4)} ms, TreeSHAP '
      '${(shapUs / 1000).toStringAsFixed(4)} ms, evaluate ${(allUs / 1000).toStringAsFixed(4)} ms per row',
    );
    expect(rawUs, lessThan(10000), reason: 'CP1 L3: classifier < 10 ms');
    expect(shapUs, lessThan(50000), reason: 'CP1 L3: SHAP < 50 ms');
  });
}
