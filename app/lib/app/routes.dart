/// Route paths. Hash URLs (Flutter's web default) keep the static build
/// working on any file server without rewrite rules.
enum ResultsEntry { fromRun }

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
  /// then plays its reveal and the route adds no transition of its own (D-030),
  /// so the two never stack. Lost on reload, which is what we want.
  static const fromRun = ResultsEntry.fromRun;
  static String reportFor(String id) => '$results/$id/report';
}
