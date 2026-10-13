/// One completed (or unassessable) screening.
library;

import 'capture.dart';
import 'explanation.dart';
import 'features.dart';
import 'kinematics.dart';
import 'landing_events.dart';
import 'pipeline.dart';
import 'pose.dart';
import 'quality.dart';
import 'risk.dart';

class Provenance {
  const Provenance({
    required this.modelVersion,
    required this.rulesVersion,
    required this.backend,
    required this.isDemo,
  });

  final String modelVersion;
  final String rulesVersion;
  final String backend;
  final bool isDemo;
}

class ScreeningResult {
  const ScreeningResult({
    required this.id,
    required this.createdAt,
    required this.config,
    required this.input,
    required this.pose,
    required this.quality,
    required this.risk,
    required this.timings,
    required this.provenance,
    this.events,
    this.kinematics,
    this.features,
    this.explanation,
  });

  final String id;
  final DateTime createdAt;
  final CaptureConfig config;
  final VideoInput input;
  final PoseData pose;
  final QualityReport quality;
  final RiskOutput risk;
  final List<StageTiming> timings;
  final Provenance provenance;

  /// Null when no landing was found or the quality gate failed.
  final LandingEvents? events;
  final KinematicSeries? kinematics;
  final FeatureVector? features;
  final Explanation? explanation;

  Verdict get verdict => risk.verdict;

  /// True when the classifier and the rule-based LESS checklist point
  /// different ways. Shown as a neutral banner; confidence is capped.
  bool get checklistDisagrees {
    final less = explanation?.less;
    return less != null && !checklistAgrees(verdict, less);
  }

  int get totalMs => timings.fold(0, (sum, t) => sum + t.ms);
}
