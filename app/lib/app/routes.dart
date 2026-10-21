/// Route paths. Hash URLs (Flutter's web default) keep the static build
/// working on any file server without rewrite rules.
library;

import '../design_system/tokens.dart' show Motion;

enum ResultsEntry { fromRun }

/// Where in a route transition the old screen is gone and the new one starts
/// (D-031); also where in the processing screen's exit the result takes over
/// (D-033).
const double routeHandover = Motion.handover;

abstract final class Routes {
  static const home = '/';
  static const newScreening = '/new';
  static const processing = '/processing';
  static const results = '/results';
  static const session = '/session';
  static const methodology = '/methodology';
  static const designSystem = '/design-system';

  /// Pose parity harness (D-019). Not linked anywhere in the UI.
  static const devPose = '/dev/pose';

  static String resultsFor(String id) => '$results/$id';

  /// Passed as `extra` when a run hands over to its result: the results screen
  /// then plays its reveal over the processing screen's exit, and the route
  /// adds no motion of its own (D-031, D-033). Lost on reload, which is what
  /// we want.
  static const fromRun = ResultsEntry.fromRun;
  static String reportFor(String id) => '$results/$id/report';
}
