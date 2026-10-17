// Time per row of the Dart evaluator + TreeSHAP (D-022) on a booster of the
// shipped model's shape (200 full depth-2 trees over the 46 inputs), in a
// JavaScript engine with production compilation:
//
//   cd app && dart compile js -O2 -o /tmp/model_timing.js tool/model_timing.dart && node /tmp/model_timing.js
//   cd app && dart run tool/model_timing.dart     # Dart VM, for comparison
//
// No file access (dart2js has none), so the trees are generated, not read;
// booster_test.dart times the shipped file itself on the VM. CP1 L3 targets:
// classifier < 10 ms, SHAP < 50 ms per row.
import 'dart:math' as math;

import 'package:acl_screening/pipeline/features/matrix.dart';
import 'package:acl_screening/pipeline/model/booster.dart';

import '../test/pipeline/model/fixtures.dart';

void main() {
  final rng = math.Random(0);
  final trees = [
    for (var t = 0; t < 200; t++)
      treeJson(
        t,
        left: [1, 3, 5, -1, -1, -1, -1],
        right: [2, 4, 6, -1, -1, -1, -1],
        split: [rng.nextInt(46), rng.nextInt(46), rng.nextInt(46), 0, 0, 0, 0],
        condition: [for (var i = 0; i < 7; i++) rng.nextDouble() * 2 - 1],
        defaultLeft: [0, 0, 0, 0, 0, 0, 0],
        cover: [10, 6, 4, 3, 3, 2, 2],
      ),
  ];
  final b = Booster.fromJson(boosterJson(trees), sha256Line: fakeSha, less: lessFixture());
  final row = {for (final f in features) f: rng.nextDouble() * 2 - 1};
  for (var i = 0; i < 200; i++) {
    b.evaluate(row);
  }
  const n = 5000;
  final x = b.input(row);
  double perRowMs(void Function() f) {
    final sw = Stopwatch()..start();
    for (var i = 0; i < n; i++) {
      f();
    }
    return sw.elapsedMicroseconds / n / 1000;
  }

  final raw = perRowMs(() => b.rawScore(x));
  final shap = perRowMs(() => b.contributions(x));
  final all = perRowMs(() => b.evaluate(row));
  // ignore: avoid_print
  print(
    'shipped-shape booster, ms per row: raw score ${raw.toStringAsFixed(4)}, TreeSHAP '
    '${shap.toStringAsFixed(4)}, evaluate ${all.toStringAsFixed(4)}',
  );
}
