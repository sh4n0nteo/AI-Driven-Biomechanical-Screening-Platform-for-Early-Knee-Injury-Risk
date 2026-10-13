/// The demo trials used in the viva and by the tests.
library;

import '../../domain/domain.dart';
import 'synthetic_dvj.dart';

/// A: elevated-risk pattern, two-view, high landmark quality. Knees move
///    inward and are fairly straight at contact, the trunk and hips are
///    upright, stance is narrow.
/// B: no elevated-risk pattern, single-view frontal (reduced confidence,
///    sagittal items estimated or not measurable).
/// C: unable to assess: foot landmarks below the confidence gate during the
///    landing.
/// D: the model and the LESS checklist disagree. Knees cave in at contact
///    and keep moving in, but the landing is otherwise soft and well flexed:
///    the model weighs the knee motion heavily and flags it; the checklist
///    scores 4 (items 5, 15 and 17).
/// E: unable to assess: no landing found (the athlete squats on the floor
///    instead of dropping from the box). Drives the second failure screen.
enum DemoTrial {
  a('A', CaptureConfig.twoView),
  b('B', CaptureConfig.singleViewFrontal),
  c('C', CaptureConfig.twoView),
  d('D', CaptureConfig.twoView),
  e('E', CaptureConfig.twoView);

  const DemoTrial(this.id, this.config);

  final String id;
  final CaptureConfig config;

  static DemoTrial? byId(String? id) => DemoTrial.values.where((t) => t.id == id).firstOrNull;

  DvjParams get params => switch (this) {
    DemoTrial.a => const DvjParams(
      seed: 1101,
      icKneeFlexionDeg: 4,
      peakKneeFlexionDeg: 80,
      icValgusDeg: 20,
      peakValgusDeg: 19,
      trunkLeanIcDeg: 8,
      trunkLeanPeakDeg: 40,
      stanceWidthRatio: 0.78,
      contactAsymmetryMs: 20,
    ),
    DemoTrial.b => const DvjParams(
      seed: 2202,
      icKneeFlexionDeg: 38,
      peakKneeFlexionDeg: 98,
      icValgusDeg: 1,
      peakValgusDeg: 2,
      stanceWidthRatio: 1.15,
      contactAsymmetryMs: 0,
      twoView: false,
    ),
    DemoTrial.c => const DvjParams(
      seed: 3303,
      dropouts: [
        VisibilityDropout(
          landmarks: {
            PoseLandmark.leftHeel,
            PoseLandmark.rightHeel,
            PoseLandmark.leftFootIndex,
            PoseLandmark.rightFootIndex,
          },
          startFrame: 36,
          endFrame: 58,
        ),
      ],
    ),
    DemoTrial.d => const DvjParams(
      seed: 4404,
      icKneeFlexionDeg: 31,
      peakKneeFlexionDeg: 92,
      icValgusDeg: 16,
      peakValgusDeg: 24,
      trunkLeanIcDeg: 13,
      trunkLeanPeakDeg: 50,
      stanceWidthRatio: 0.88,
      contactAsymmetryMs: 12,
    ),
    DemoTrial.e => const DvjParams(seed: 5505, dropFromBox: false),
  };

  /// Simulated stage durations (ms). A's total is 8.4 s.
  Map<PipelineStage, int> get stageMs => switch (this) {
    DemoTrial.a => const {
      PipelineStage.validate: 210,
      PipelineStage.pose: 5120,
      PipelineStage.events: 340,
      PipelineStage.kinematics: 410,
      PipelineStage.score: 260,
      PipelineStage.explain: 2060,
    },
    DemoTrial.b => const {
      PipelineStage.validate: 198,
      PipelineStage.pose: 2680,
      PipelineStage.events: 300,
      PipelineStage.kinematics: 380,
      PipelineStage.score: 240,
      PipelineStage.explain: 1650,
    },
    DemoTrial.c => const {PipelineStage.validate: 205, PipelineStage.pose: 4890},
    DemoTrial.d => const {
      PipelineStage.validate: 204,
      PipelineStage.pose: 4870,
      PipelineStage.events: 320,
      PipelineStage.kinematics: 395,
      PipelineStage.score: 250,
      PipelineStage.explain: 1980,
    },
    DemoTrial.e => const {PipelineStage.validate: 190, PipelineStage.pose: 4980, PipelineStage.events: 260},
  };
}
