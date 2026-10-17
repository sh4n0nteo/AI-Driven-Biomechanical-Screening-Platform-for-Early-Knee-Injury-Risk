/// One regression tree of the shipped booster (D-022), as xgboost's JSON
/// stores it: parallel arrays indexed by node id (the ids xgboost's pred_leaf
/// reports).
///
/// Split rule, as xgboost's CPU code: the input is float32 (the caller casts
/// it), `x < condition` goes left, NaN takes `default_left`. Conditions and
/// leaf values are float32 in the file; a leaf's value is its
/// `split_conditions` entry (learning rate already applied), `base_weights` is
/// not used by evaluation or TreeSHAP.
library;

import 'dart:typed_data';

import 'errors.dart';

class Tree {
  Tree._(this.left, this.right, this.split, this.condition, this.defaultLeft, this.cover);

  factory Tree.fromJson(Map<String, Object?> json, int nFeatures) {
    List<Object?> arr(String key) {
      final v = json[key];
      if (v is! List<Object?>) throw ModelError("tree ${json['id']}: missing '$key'");
      return v;
    }

    final n = int.parse((json['tree_param']! as Map<String, Object?>)['num_nodes']! as String);
    final keys = [
      'left_children',
      'right_children',
      'split_indices',
      'split_conditions',
      'default_left',
      'sum_hessian',
      'split_type',
    ];
    for (final k in keys) {
      if (arr(k).length != n) throw ModelError("tree ${json['id']}: '$k' has ${arr(k).length} != $n nodes");
    }
    if (arr('split_type').any((t) => t != 0)) {
      throw ModelError("tree ${json['id']}: only numerical splits are supported");
    }
    if (arr('categories').isNotEmpty) throw ModelError("tree ${json['id']}: categorical splits");
    Int32List ints(String k) => Int32List.fromList([for (final v in arr(k)) v! as int]);
    Float32List f32(String k) => Float32List.fromList([for (final v in arr(k)) (v! as num).toDouble()]);
    final t = Tree._(
      ints('left_children'),
      ints('right_children'),
      ints('split_indices'),
      f32('split_conditions'),
      Uint8List.fromList([for (final v in arr('default_left')) v! as int]),
      Float64List.fromList([for (final v in arr('sum_hessian')) (v! as num).toDouble()]),
    );
    for (var i = 0; i < n; i++) {
      if (t.isLeaf(i) != (t.right[i] == -1)) throw ModelError('tree ${json['id']}: node $i half a leaf');
      if (!t.isLeaf(i) && (t.split[i] < 0 || t.split[i] >= nFeatures)) {
        throw ModelError('tree ${json['id']}: node $i splits on feature ${t.split[i]}');
      }
    }
    return t;
  }

  final Int32List left, right, split;

  /// Split condition of an internal node, value of a leaf (float32).
  final Float32List condition;
  final Uint8List defaultLeft;

  /// sum_hessian: the node's cover, TreeSHAP's weights.
  final Float64List cover;

  int get nodes => left.length;

  bool isLeaf(int node) => left[node] == -1;

  /// The child an input row goes to at internal `node`; x is float32 already.
  int next(int node, Float32List x) {
    final v = x[split[node]];
    if (v.isNaN) return defaultLeft[node] == 1 ? left[node] : right[node];
    return v < condition[node] ? left[node] : right[node];
  }

  /// Node id of the leaf x reaches.
  int leaf(Float32List x) {
    var n = 0;
    while (!isLeaf(n)) {
      n = next(n, x);
    }
    return n;
  }
}
