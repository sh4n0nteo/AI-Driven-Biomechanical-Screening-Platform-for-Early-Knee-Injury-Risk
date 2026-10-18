/// The shipped classifier (D-022): model v1c D as xgboost's own JSON
/// (shared/model_v1c_d.json; v1c since D-026 d), evaluated and explained here in pure Dart,
/// with no ONNX runtime. The estimate and its explanation come from the same
/// trees, so the attributions add up to the raw score the estimate is clipped
/// from.
///
/// - Input: exactly the row featureRow produces (features/matrix.dart), NaN =
///   MISSING. Every value is cast to float32 before any split comparison, as
///   xgboost's DMatrix does; a value that is +-inf in float32 is refused, as
///   xgboost refuses it.
/// - Raw score: base_score plus the leaf of every tree, accumulated in float32
///   in tree order (xgboost's CPU loop); bit-equal to xgboost on the goldens.
/// - TreeSHAP: tree_shap.dart. Additivity (base value + sum of attributions =
///   raw score within 1e-5, D-017 amendment) is checked on every call.
/// - Estimate: the raw score clipped to [0, LESS maximum], AFTER that check;
///   `clipped` says whether the clip changed it.
///
/// Everything the file says is read from it; nothing assumes an xgboost
/// default. A file with another objective, booster, split type, target count
/// or input order is refused.
library;

import 'dart:typed_data';

import '../config.dart';
import '../features/matrix.dart' show features;
import 'errors.dart';
import 'tree.dart';
import 'tree_shap.dart';

/// D-017 amendment: float32 rounding over ~46 attributions x 200 trees.
const additivityTolerance = 1e-5;

/// One evaluated row.
class ModelEstimate {
  const ModelEstimate({
    required this.estimate,
    required this.rawScore,
    required this.clipped,
    required this.attributions,
    required this.baseValue,
    required this.leaves,
    required this.modelVersion,
    required this.modelSha256,
  });

  /// rawScore clipped to the LESS range (what the app shows).
  final double estimate;

  /// The trees' sum before the clip (float32 value).
  final double rawScore;

  /// True only when the clip changed the value.
  final bool clipped;

  /// Per input column, in feature_dictionary.csv order (score points; positive
  /// raises the estimate).
  final Map<String, double> attributions;

  /// The model's output at the reference point (base_score + root means).
  final double baseValue;

  /// Node id of the leaf reached in every tree.
  final Int32List leaves;

  final String modelVersion;
  final String modelSha256;
}

class Booster {
  Booster._(
    this.featureNames,
    this.baseScore,
    this.trees,
    this.modelVersion,
    this.modelSha256,
    this.xgboostVersion,
    this._maxScore,
  ) : _means = [for (final t in trees) nodeMeans(t)];

  /// [json] = the decoded model file; [sha256Line] = its `.sha256` file
  /// (`<hex>  <name>`); [less] gives the clip's upper bound.
  factory Booster.fromJson(
    Map<String, Object?> json, {
    required String sha256Line,
    required LessConfig less,
  }) {
    Map<String, Object?> obj(Map<String, Object?> m, String k) {
      final v = m[k];
      if (v is! Map<String, Object?>) throw ModelError("model file: missing '$k'");
      return v;
    }

    final learner = obj(json, 'learner');
    final objective = obj(learner, 'objective')['name'];
    if (objective != 'reg:squarederror') throw ModelError('objective $objective: only reg:squarederror');
    final param = obj(learner, 'learner_model_param');
    if (param['num_target'] != '1' || param['num_class'] != '0') {
      throw const ModelError('only single-target regression is supported');
    }
    final names = (learner['feature_names']! as List<Object?>).cast<String>();
    final expected = features;
    if (names.length != expected.length ||
        [for (var i = 0; i < names.length; i++) names[i] == expected[i]].contains(false)) {
      throw ModelError('feature_names differ from feature_dictionary.csv order: $names');
    }
    if (param['num_feature'] != '${names.length}') throw ModelError('num_feature ${param['num_feature']}');
    final gb = obj(learner, 'gradient_booster');
    if (gb['name'] != 'gbtree') throw ModelError("booster ${gb['name']}: only gbtree");
    final model = obj(gb, 'model');
    final gp = obj(model, 'gbtree_model_param');
    if (gp['num_parallel_tree'] != '1') throw const ModelError('num_parallel_tree must be 1');
    final treesJson = (model['trees']! as List<Object?>).cast<Map<String, Object?>>();
    if (gp['num_trees'] != '${treesJson.length}') throw const ModelError('num_trees != trees');
    if ((model['tree_info']! as List<Object?>).any((g) => g != 0)) {
      throw const ModelError('tree_info: every tree must belong to target 0');
    }
    final hex = sha256Line.split(' ').first;
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) throw ModelError('bad sha256 line: $sha256Line');
    final attributes = (learner['attributes'] as Map<String, Object?>?) ?? const {};
    return Booster._(
      names,
      _baseScore(param['base_score']! as String),
      [for (final t in treesJson) Tree.fromJson(t, names.length)],
      (attributes['model_version'] as String?) ?? '',
      hex,
      (json['version']! as List<Object?>).cast<int>(),
      less.maxScore.toDouble(),
    );
  }

  final List<String> featureNames;

  /// float32, from learner_model_param.base_score.
  final double baseScore;
  final List<Tree> trees;
  final String modelVersion;
  final String modelSha256;
  final List<int> xgboostVersion;
  final double _maxScore;
  final List<Float64List> _means;

  /// base_score is a string: "3.0" or, in xgboost 3.x, a one-element vector
  /// "[3.0196078E0]". Exactly one value is accepted.
  static double _baseScore(String s) {
    final inner = s.startsWith('[') && s.endsWith(']') ? s.substring(1, s.length - 1) : s;
    final parts = inner.split(',');
    if (parts.length != 1) throw ModelError('base_score $s: expected one value');
    return (Float32List(1)..[0] = double.parse(parts.single.trim()))[0];
  }

  /// The row as xgboost sees it: float32, in featureNames order.
  Float32List input(Map<String, double> row) {
    if (row.length != featureNames.length || !featureNames.every(row.containsKey)) {
      final extra = row.keys.where((k) => !featureNames.contains(k)).toList();
      final missing = featureNames.where((k) => !row.containsKey(k)).toList();
      throw ModelError('row columns differ from the model input: extra $extra, missing $missing');
    }
    final x = Float32List.fromList([for (final n in featureNames) row[n]!]);
    for (var i = 0; i < x.length; i++) {
      if (x[i].isInfinite) {
        throw ModelError(
          '${featureNames[i]} = ${row[featureNames[i]]} is infinite in float32 '
          '(xgboost refuses such input)',
        );
      }
    }
    return x;
  }

  /// Raw score and leaves for a float32 row: base_score, then each tree's
  /// leaf, added in float32 in tree order.
  (double, Int32List) rawScore(Float32List x) {
    final acc = Float32List(1)..[0] = baseScore;
    final leaves = Int32List(trees.length);
    for (var i = 0; i < trees.length; i++) {
      leaves[i] = trees[i].leaf(x);
      acc[0] += trees[i].condition[leaves[i]];
    }
    return (acc[0], leaves);
  }

  /// TreeSHAP for a float32 row: p attributions, then the base value.
  Float64List contributions(Float32List x) {
    final phi = Float64List(featureNames.length + 1);
    for (var i = 0; i < trees.length; i++) {
      treeShap(trees[i], _means[i], x, phi);
    }
    phi[featureNames.length] += baseScore;
    return phi;
  }

  /// Estimate and explanation for one featureRow.
  ModelEstimate evaluate(Map<String, double> row) {
    final x = input(row);
    final (raw, leaves) = rawScore(x);
    final phi = contributions(x);
    var sum = 0.0;
    for (final v in phi) {
      sum += v;
    }
    if ((sum - raw).abs() > additivityTolerance) {
      throw ModelError('TreeSHAP additivity off by ${(sum - raw).abs()} > $additivityTolerance');
    }
    final estimate = raw.clamp(0.0, _maxScore);
    return ModelEstimate(
      estimate: estimate,
      rawScore: raw,
      clipped: estimate != raw,
      attributions: {for (var i = 0; i < featureNames.length; i++) featureNames[i]: phi[i]},
      baseValue: phi[featureNames.length],
      leaves: leaves,
      modelVersion: modelVersion,
      modelSha256: modelSha256,
    );
  }
}
