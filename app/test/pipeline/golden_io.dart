import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:acl_screening/pipeline/config.dart';

/// Shared by the golden and parity tests: JSON I/O with the goldens' NaN
/// encoding, the shared config files, and per-stage max |delta| bookkeeping.

const goldenDir = '../ml/tests/data/pipeline_golden';

/// Reads a JSON file, gunzipping `.gz` (the trial goldens are gzipped).
Object? readAny(String path) {
  final bytes = File(path).readAsBytesSync();
  return jsonDecode(utf8.decode(path.endsWith('.gz') ? gzip.decode(bytes) : bytes));
}

Map<String, Object?> readJson(String path) => readAny(path)! as Map<String, Object?>;

PipelineConfig loadPipelineConfig() => PipelineConfig.fromJson(readJson('../shared/pipeline_config.json'));
LessConfig loadLessConfig() => LessConfig.fromJson(readJson('../shared/less_rules.json'));

/// Golden number: "NaN" -> NaN, null -> null.
double? num_(Object? v) => v == null ? null : (v == 'NaN' ? double.nan : (v as num).toDouble());
double numNN(Object? v) => num_(v)!;
Float64List vec(Object? v) => Float64List.fromList([for (final x in v! as List<Object?>) numNN(x)]);
List<Float64List> mat(Object? v) => [for (final r in v! as List<Object?>) vec(r)];

/// Max |delta| per stage, and exact-match failures, over a whole test run.
class Deltas {
  final Map<String, double> max = {};
  final List<String> failures = [];

  /// Compares numbers: NaN must match NaN, null must match null, else |d| <= tol.
  void num(String stage, String where, double? want, double? got, double tol) {
    if (want == null || got == null) {
      if (want != got) failures.add('$stage $where: want $want, got $got');
      return;
    }
    if (want.isNaN || got.isNaN) {
      if (want.isNaN != got.isNaN) failures.add('$stage $where: want $want, got $got (NaN pattern)');
      return;
    }
    final d = (want - got).abs();
    max[stage] = (max[stage] ?? 0) > d ? max[stage]! : d;
    if (!(d <= tol)) failures.add('$stage $where: want $want, got $got (|d| = $d > $tol)');
  }

  void list(String stage, String where, List<double?> want, List<double?> got, double tol) {
    if (want.length != got.length) {
      failures.add('$stage $where: length ${want.length} vs ${got.length}');
      return;
    }
    for (var i = 0; i < want.length; i++) {
      num(stage, '$where[$i]', want[i], got[i], tol);
    }
    max.putIfAbsent(stage, () => 0);
  }

  void exact(String stage, String where, Object? want, Object? got) {
    max.putIfAbsent(stage, () => 0);
    if (jsonEncode(want) != jsonEncode(got)) failures.add('$stage $where: want $want, got $got');
  }

  String report() => [
    for (final e in max.entries) '  ${e.key.padRight(28)} max |d| = ${e.value.toStringAsExponential(2)}',
  ].join('\n');
}
