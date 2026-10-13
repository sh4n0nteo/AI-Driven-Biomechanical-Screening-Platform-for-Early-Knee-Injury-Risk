/// Hand-authored linear stand-in for the trained classifier (M5) with exact
/// SHAP attributions (M6).
///
/// For a linear model f(x) = b + sum_i w_i * (x_i - mu_i) with independent
/// features, the interventional SHAP value of feature i is exactly
/// w_i * (x_i - mu_i), and the base value is b (the output at the reference
/// point mu). Additivity, base + sum(phi) = f(x), therefore holds for every
/// input by construction. Weights and references below are illustrative, not
/// fitted to data; the real model replaces this whole file.
library;

import 'dart:math' as math;

import '../../domain/domain.dart';

/// Model output for one feature vector.
class MockModelOutput {
  const MockModelOutput({required this.baseValue, required this.attributions});

  final double baseValue;
  final List<Attribution> attributions;

  double get logit => attributions.fold(baseValue, (sum, a) => sum + a.value);

  /// Calibrated score. The mock's calibration is the logistic function itself.
  double get score => 1 / (1 + math.exp(-logit));
}

/// One linear term: which feature it reads, its weight (logit per unit) and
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

  static const String version = 'mock-linear 0.1';

  /// Model output at the reference point (logit).
  static const double intercept = -0.3;

  static final List<_Term> _terms = [
    // More knee valgus at contact pushes toward elevated.
    _Term((fv) => _worse(fv, FeatureId.fppaIcLeft, FeatureId.fppaIcRight, higherIsWorse: true), 0.09, 4),
    // Straighter knees at contact push toward elevated.
    _Term(
      (fv) => _worse(fv, FeatureId.kneeFlexionIcLeft, FeatureId.kneeFlexionIcRight, higherIsWorse: false),
      -0.06,
      28,
    ),
    // Narrower stance pushes toward elevated.
    _Term((fv) => _single(fv, FeatureId.stanceWidthIc), -2.2, 1.05),
    // More trunk flexion at contact pushes toward not flagged.
    _Term((fv) => _single(fv, FeatureId.trunkFlexionIc), -0.03, 15),
    // Less knee flexion through the landing pushes toward elevated.
    _Term((fv) => _single(fv, FeatureId.kneeFlexionDisplacement), -0.025, 55),
    // Knees collapsing inward during the landing push toward elevated.
    _Term((fv) => _single(fv, FeatureId.valgusDisplacement), 0.06, 5),
    // Asymmetric contact pushes toward elevated.
    _Term((fv) => _single(fv, FeatureId.contactOffset), 0.01, 10),
  ];

  MockModelOutput evaluate(FeatureVector fv) {
    final attributions = <Attribution>[];
    for (final term in _terms) {
      final read = term.read(fv);
      if (read == null) continue;
      final (id, observed) = read;
      attributions.add(
        Attribution(feature: id, value: term.weight * (observed.value - term.reference), observed: observed),
      );
    }
    return MockModelOutput(baseValue: intercept, attributions: attributions);
  }
}
