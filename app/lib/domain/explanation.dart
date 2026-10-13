/// M6: explanation (feature attributions) plus the LESS checklist.
library;

import 'features.dart';
import 'less.dart';

/// One feature's signed contribution to the model output, in logit space.
/// Positive pushes toward an elevated-risk pattern.
class Attribution {
  const Attribution({required this.feature, required this.value, required this.observed});

  final FeatureId feature;
  final double value;

  /// The measured feature value it explains (shown next to the bar).
  final FeatureValue observed;
}

class Explanation {
  const Explanation({required this.baseValue, required this.attributions, required this.less});

  /// Expected model output (logit) over the reference population.
  final double baseValue;
  final List<Attribution> attributions;
  final LessResult less;

  /// SHAP additivity: base value plus attributions equals the model output.
  double get outputLogit => attributions.fold(baseValue, (sum, a) => sum + a.value);

  /// Attributions ordered by absolute size, largest first.
  List<Attribution> get ranked => [...attributions]..sort((a, b) => b.value.abs().compareTo(a.value.abs()));
}
