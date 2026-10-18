/// M6: explanation (feature attributions) plus the LESS checklist.
library;

import 'features.dart';
import 'less.dart';

/// One input's signed contribution to the estimated mocap-rule LESS score,
/// in score points. Positive raises the estimate.
///
/// Exactly one of [feature] (the demo model's domain feature) and [column]
/// (the shipped model's input column, feature_dictionary.csv) is set.
class Attribution {
  const Attribution({required this.value, this.feature, this.column, this.observed, this.frame})
    : assert((feature == null) != (column == null));

  final FeatureId? feature;
  final String? column;
  final double value;

  /// The measured input value it explains (shown next to the bar); null when
  /// the input was not measured (MISSING, NaN in the model row).
  final double? observed;

  /// The frame the input is read at, for "show in player"; null = the
  /// feature's usual event frame.
  final int? frame;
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
