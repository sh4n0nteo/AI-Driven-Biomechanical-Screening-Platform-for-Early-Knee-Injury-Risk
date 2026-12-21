/// The joint-angle curves the results screen draws. Every value is the real
/// pipeline's (app/lib/pipeline/kinematics), so the curves, the checklist and
/// the estimate always agree.
library;

import 'pose.dart';

/// How a value was obtained.
enum MeasurementBasis {
  /// Measured in the plane it lives in (e.g. knee flexion from the side view).
  measured,

  /// Inferred from another view (e.g. knee flexion from frontal foreshortening).
  estimated,
}

/// Per-frame curves for the results charts and the player overlay.
class KinematicSeries {
  KinematicSeries({
    required this.kneeFlexionLeft,
    required this.kneeFlexionRight,
    required this.fppaLeft,
    required this.fppaRight,
    required this.kneeFlexionBasis,
    this.trunkSeries,
  });

  final List<double> kneeFlexionLeft;
  final List<double> kneeFlexionRight;
  final List<double> fppaLeft;
  final List<double> fppaRight;

  /// Null in single-view capture (trunk flexion needs the side view).
  final List<double>? trunkSeries;
  final MeasurementBasis kneeFlexionBasis;

  List<double> kneeSeries(Side side) => side == Side.left ? kneeFlexionLeft : kneeFlexionRight;
  List<double> fppaSeries(Side side) => side == Side.left ? fppaLeft : fppaRight;
}
