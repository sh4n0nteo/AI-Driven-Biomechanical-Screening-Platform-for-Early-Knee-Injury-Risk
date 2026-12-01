/// One completed (or unassessable) screening.
library;

import 'capture.dart';
import 'explanation.dart';
import 'features.dart';
import 'kinematics.dart';
import 'landing_events.dart';
import 'pipeline.dart';
import 'pose.dart';
import 'pose_delegate.dart';
import 'quality.dart';
import 'score.dart';

class Provenance {
  const Provenance({
    required this.modelVersion,
    required this.rulesVersion,
    required this.backend,
    required this.isDemo,
    required this.delegate,
    required this.poseRan,
    this.modelSha256,
  });

  final String modelVersion;
  final String rulesVersion;
  final String backend;
  final bool isDemo;

  /// The pose delegate of this run, which selects the range and checklist
  /// bias shown (D-020). For demo data it is the delegate the browser would
  /// use: no pose model runs ([poseRan] false).
  final DelegateChoice delegate;
  final bool poseRan;

  /// SHA-256 of the shipped model file (real runs; null for demo data).
  final String? modelSha256;
}

/// What the real pipeline computed on the way to the result, for the
/// end-to-end parity harness (D-027 8) to locate the first stage that differs.
/// Never shown; never stored.
class RunTrace {
  const RunTrace({
    this.syncLag,
    this.syncTrackLags,
    this.featureRow,
    this.items,
    this.rawEstimate,
    this.leaves,
  });

  final int? syncLag;
  final Map<String, int?>? syncTrackLags;
  final Map<String, double>? featureRow;
  final Map<int, int?>? items;
  final double? rawEstimate;
  final List<int>? leaves;
}

class ScreeningResult {
  const ScreeningResult({
    required this.id,
    required this.createdAt,
    required this.config,
    required this.input,
    required this.pose,
    required this.quality,
    required this.score,
    required this.timings,
    required this.provenance,
    this.events,
    this.kinematics,
    this.features,
    this.explanation,
    this.trace,
    this.adjustedChecklist,
  });

  final String id;
  final DateTime createdAt;
  final CaptureConfig config;
  final VideoInput input;
  final PoseData pose;
  final QualityReport quality;
  final ScoreEstimate score;
  final List<StageTiming> timings;
  final Provenance provenance;

  /// Null when no landing was found or the quality gate failed.
  final LandingEvents? events;
  final KinematicSeries? kinematics;
  final FeatureVector? features;
  final Explanation? explanation;

  /// Real runs only (D-027 8).
  final RunTrace? trace;

  /// The complete two-view CPU checklist after the D-037 offset. Only real,
  /// successfully scored runs in the evaluated configuration have this value.
  final double? adjustedChecklist;

  bool get reviewSuggested => adjustedChecklist != null && adjustedChecklist! >= score.cutoff;

  ScoreState get state => score.state;

  int get totalMs => timings.fold(0, (sum, t) => sum + t.ms);
}
