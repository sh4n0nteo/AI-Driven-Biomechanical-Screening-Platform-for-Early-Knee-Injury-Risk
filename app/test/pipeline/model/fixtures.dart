import 'package:acl_screening/pipeline/config.dart';
import 'package:acl_screening/pipeline/features/matrix.dart';

/// Hand-written booster files in xgboost 3.2.0's JSON layout (the shape of
/// shared/model_v1c_d.json), for analytic tests and timing. No dart:io, so
/// the timing test also runs in Chrome.

Map<String, Object?> treeJson(
  int id, {
  required List<int> left,
  required List<int> right,
  required List<int> split,
  required List<double> condition,
  required List<int> defaultLeft,
  required List<double> cover,
}) {
  final n = left.length;
  return {
    'id': id,
    'tree_param': {
      'num_deleted': '0',
      'num_feature': '${features.length}',
      'num_nodes': '$n',
      'size_leaf_vector': '1',
    },
    'left_children': left,
    'right_children': right,
    'parents': [
      for (var i = 0; i < n; i++)
        i == 0
            ? 2147483647
            : [for (var p = 0; p < n; p++) p].firstWhere((p) => left[p] == i || right[p] == i),
    ],
    'split_indices': split,
    'split_conditions': condition,
    'split_type': List.filled(n, 0),
    'default_left': defaultLeft,
    'sum_hessian': cover,
    'base_weights': condition,
    'loss_changes': List.filled(n, 0.0),
    'categories': <int>[],
    'categories_nodes': <int>[],
    'categories_segments': <int>[],
    'categories_sizes': <int>[],
  };
}

Map<String, Object?> boosterJson(List<Map<String, Object?>> trees, {String baseScore = '[5E-1]'}) => {
  'learner': {
    'attributes': {'model_version': 'hand-written'},
    'feature_names': features,
    'feature_types': <String>[],
    'gradient_booster': {
      'model': {
        'cats': {'enc': <int>[], 'feature_segments': <int>[], 'sorted_idx': <int>[]},
        'gbtree_model_param': {'num_parallel_tree': '1', 'num_trees': '${trees.length}'},
        'iteration_indptr': [for (var i = 0; i <= trees.length; i++) i],
        'tree_info': List.filled(trees.length, 0),
        'trees': trees,
      },
      'name': 'gbtree',
    },
    'learner_model_param': {
      'base_score': baseScore,
      'boost_from_average': '0',
      'num_class': '0',
      'num_feature': '${features.length}',
      'num_target': '1',
    },
    'objective': {
      'name': 'reg:squarederror',
      'reg_loss_param': {'scale_pos_weight': '1'},
    },
  },
  'version': [3, 2, 0],
};

const fakeSha = '0000000000000000000000000000000000000000000000000000000000000000  hand.json';

/// The LESS range [0, 19] without dart:io: 17 items, maxPoints summing to 19
/// as in shared/less_rules.json (items 16 and 17 score up to 2).
LessConfig lessFixture() => LessConfig.fromJson({
  'cutoff': {'comparison': '>=', 'value': 5},
  'items': [
    for (var n = 1; n <= 17; n++) {'number': n, 'maxPoints': n >= 16 ? 2 : 1},
  ],
});
