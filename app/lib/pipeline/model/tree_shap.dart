/// Exact path-dependent TreeSHAP (Lundberg, Erion & Lee 2018, Algorithm 2;
/// Lundberg et al. 2020), main effects only: a port of xgboost's
/// RegTree::CalculateContributions (src/tree/tree_model.cc), the code behind
/// pred_contribs that the Python evaluation used (ml/src/aclscreen/model).
///
/// - The path is "hot" along the branch the row takes (NaN -> default_left),
///   "cold" along the other; zero fraction = child cover / node cover.
/// - A feature seen again on the path is unwound and re-extended (xgboost's
///   path_index search).
/// - Node mean values: xgboost's FillNodeMeanValues, the children's means
///   weighted by their cover and divided by the node's own cover.
/// - Base value = base_score + the sum of the trees' root means.
///
/// xgboost keeps these values in float32; here they are doubles, so
/// attributions agree with xgboost to ~1e-6, not bit for bit (golden test).
library;

import 'dart:typed_data';

import 'tree.dart';

class _Step {
  _Step(this.feature, this.zeroFraction, this.oneFraction, this.weight);

  int feature;
  double zeroFraction, oneFraction, weight;

  _Step copy() => _Step(feature, zeroFraction, oneFraction, weight);
}

/// Mean value of every node, children weighted by cover (FillNodeMeanValues).
Float64List nodeMeans(Tree t) {
  final means = Float64List(t.nodes);
  double fill(int n) {
    if (t.isLeaf(n)) return means[n] = t.condition[n];
    final l = t.left[n], r = t.right[n];
    return means[n] = (fill(l) * t.cover[l] + fill(r) * t.cover[r]) / t.cover[n];
  }

  fill(0);
  return means;
}

void _extend(List<_Step> path, int depth, double zero, double one, int feature) {
  path.add(_Step(feature, zero, one, depth == 0 ? 1.0 : 0.0));
  for (var i = depth - 1; i >= 0; i--) {
    path[i + 1].weight += one * path[i].weight * (i + 1) / (depth + 1);
    path[i].weight = zero * path[i].weight * (depth - i) / (depth + 1);
  }
}

void _unwind(List<_Step> path, int depth, int at) {
  final one = path[at].oneFraction, zero = path[at].zeroFraction;
  var nextOne = path[depth].weight;
  for (var i = depth - 1; i >= 0; i--) {
    if (one != 0) {
      final tmp = path[i].weight;
      path[i].weight = nextOne * (depth + 1) / ((i + 1) * one);
      nextOne = tmp - path[i].weight * zero * (depth - i) / (depth + 1);
    } else {
      path[i].weight = path[i].weight * (depth + 1) / (zero * (depth - i));
    }
  }
  for (var i = at; i < depth; i++) {
    path[i]
      ..feature = path[i + 1].feature
      ..zeroFraction = path[i + 1].zeroFraction
      ..oneFraction = path[i + 1].oneFraction;
  }
  path.removeLast();
}

double _unwoundSum(List<_Step> path, int depth, int at) {
  final one = path[at].oneFraction, zero = path[at].zeroFraction;
  var nextOne = path[depth].weight;
  var total = 0.0;
  for (var i = depth - 1; i >= 0; i--) {
    if (one != 0) {
      final tmp = nextOne * (depth + 1) / ((i + 1) * one);
      total += tmp;
      nextOne = path[i].weight - tmp * zero * ((depth - i) / (depth + 1));
    } else {
      total += (path[i].weight / zero) / ((depth - i) / (depth + 1));
    }
  }
  return total;
}

void _recurse(
  Tree t,
  Float32List x,
  Float64List phi,
  int node,
  int depth,
  List<_Step> parent,
  double parentZero,
  double parentOne,
  int parentFeature,
) {
  // Each level works on its own copy of the parent's path (xgboost copies too).
  final path = [for (final s in parent) s.copy()];
  _extend(path, depth, parentZero, parentOne, parentFeature);
  if (t.isLeaf(node)) {
    final value = t.condition[node];
    for (var i = 1; i <= depth; i++) {
      final w = _unwoundSum(path, depth, i);
      phi[path[i].feature] += w * (path[i].oneFraction - path[i].zeroFraction) * value;
    }
    return;
  }
  final hot = t.next(node, x);
  final cold = hot == t.left[node] ? t.right[node] : t.left[node];
  final w = t.cover[node];
  final hotZero = t.cover[hot] / w, coldZero = t.cover[cold] / w;
  var incomingZero = 1.0, incomingOne = 1.0;
  var d = depth;
  final f = t.split[node];
  final at = path.indexWhere((s) => s.feature == f);
  if (at != -1) {
    incomingZero = path[at].zeroFraction;
    incomingOne = path[at].oneFraction;
    _unwind(path, d, at);
    d -= 1;
  }
  _recurse(t, x, phi, hot, d + 1, path, hotZero * incomingZero, incomingOne, f);
  _recurse(t, x, phi, cold, d + 1, path, coldZero * incomingZero, 0, f);
}

/// Adds tree t's attributions for x to phi[0..p-1] and its root mean to
/// phi[p] (the base value column, as xgboost's layout).
void treeShap(Tree t, Float64List means, Float32List x, Float64List phi) {
  phi[phi.length - 1] += means[0];
  _recurse(t, x, phi, 0, 0, const [], 1, 1, -1);
}
