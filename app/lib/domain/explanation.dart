/// M6: explanation (feature attributions) plus the LESS checklist.
library;

import 'features.dart';
import 'less.dart';

/// One feature's signed contribution to the estimated mocap-rule LESS score,
/// in score points. Positive raises the estimate.
class Attribution {
  const Attribution({required this.feature, required this.value, required this.observed});

  final FeatureId feature;
  final double value;

  /// The measured feature value it explains (shown next to the bar).
  final FeatureValue observed;
}

class Explanation {
  const Explanation({required this.baseValue, required this.attributions, required this.less});

  /// Model output (score points) at the reference point.
  final double baseValue;
  final List<Attribution> attributions;
  final LessResult less;

  /// SHAP additivity in score space: base value plus attributions equals the
  /// unclipped estimate.
  double get outputScore => attributions.fold(baseValue, (sum, a) => sum + a.value);

  /// Attributions ordered by absolute size, largest first.
  List<Attribution> get ranked => [...attributions]..sort((a, b) => b.value.abs().compareTo(a.value.abs()));
}
