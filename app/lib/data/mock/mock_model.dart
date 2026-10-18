/// Hand-authored linear stand-in for the trained model (M5), which estimates
/// the mocap-rule LESS total (D-015, D-018), with exact SHAP attributions (M6).
///
/// For a linear model f(x) = b + sum_i w_i * (x_i - mu_i) with independent
/// features, the interventional SHAP value of feature i is exactly
/// w_i * (x_i - mu_i), and the base value is b (the output at the reference
/// point mu). Additivity, base + sum(phi) = f(x), therefore holds for every
/// input by construction, in score points. Weights, references and the base
/// value below are illustrative, not fitted to data; the real model replaces
/// this whole file.
library;

import '../../domain/domain.dart';

/// Model output for one feature vector.
class MockModelOutput {
  const MockModelOutput({required this.baseValue, required this.attributions});

  final double baseValue;
  final List<Attribution> attributions;

  /// Estimated mocap-rule LESS total, before clipping to the scale.
  double get estimate => attributions.fold(baseValue, (sum, a) => sum + a.value);
}

/// One linear term: which feature it reads, its weight (score points per
/// unit) and
/// its reference value (population mean).
class _Term {
  const _Term(this.read, this.weight, this.reference);

  /// Returns the feature id and value this term uses, or null if the feature
  /// is not measurable in this capture (then it contributes nothing: the
  /// feature is imputed at its reference value).
  final (FeatureId, FeatureValue)? Function(FeatureVector) read;
  final double weight;
  final double reference;
}

(FeatureId, FeatureValue)? _single(FeatureVector fv, FeatureId id) {
  final v = fv[id];
  return v == null ? null : (id, v);
}

/// The worse of two per-leg features (max or min), keeping which leg it was.
(FeatureId, FeatureValue)? _worse(
  FeatureVector fv,
  FeatureId left,
  FeatureId right, {
  required bool higherIsWorse,
}) {
  final l = fv[left];
  final r = fv[right];
  if (l == null || r == null) return l != null ? (left, l) : (r != null ? (right, r) : null);
  final pickLeft = higherIsWorse ? l.value >= r.value : l.value <= r.value;
  return pickLeft ? (left, l) : (right, r);
}

class MockRiskModel {
  const MockRiskModel();

  static const String version = 'mock-linear 0.2';

  /// Model output at the reference point (score points).
  static const double intercept = 1.95;

  static final List<_Term> _terms = [
    // More knee valgus at contact raises the estimate.
    _Term((fv) => _worse(fv, FeatureId.fppaIcLeft, FeatureId.fppaIcRight, higherIsWorse: true), 0.04, 4),
    // Straighter knees at contact raise the estimate.
    _Term(
      (fv) => _worse(fv, FeatureId.kneeFlexionIcLeft, FeatureId.kneeFlexionIcRight, higherIsWorse: false),
      -0.028,
      28,
    ),
    // Narrower stance raises the estimate.
    _Term((fv) => _single(fv, FeatureId.stanceWidthIc), -1.0, 1.05),
    // More trunk flexion at contact lowers the estimate.
    _Term((fv) => _single(fv, FeatureId.trunkFlexionIc), -0.014, 15),
    // Less knee flexion through the landing raises the estimate.
    _Term((fv) => _single(fv, FeatureId.kneeFlexionDisplacement), -0.012, 55),
    // Knees collapsing inward during the landing raise the estimate.
    _Term((fv) => _single(fv, FeatureId.valgusDisplacement), 0.028, 5),
    // Asymmetric contact raises the estimate.
    _Term((fv) => _single(fv, FeatureId.contactOffset), 0.005, 10),
  ];

  MockModelOutput evaluate(FeatureVector fv) {
    final attributions = <Attribution>[];
    for (final term in _terms) {
      final read = term.read(fv);
      if (read == null) continue;
      final (id, observed) = read;
      attributions.add(
        Attribution(
          feature: id,
          value: term.weight * (observed.value - term.reference),
          observed: observed.value,
          frame: observed.frame,
        ),
      );
    }
    return MockModelOutput(baseValue: intercept, attributions: attributions);
  }
}
