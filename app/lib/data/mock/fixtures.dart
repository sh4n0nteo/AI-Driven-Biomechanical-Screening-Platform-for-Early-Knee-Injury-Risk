/// The demo trials used in the viva and by the tests.
library;

import '../../domain/domain.dart';
import 'synthetic_dvj.dart';

/// Ranges come from the installed model's limits for the run's delegate (D-018, D-020).
///
/// A: range crosses the cut-off, two-view, high landmark quality. Knees move
///    inward and are fairly straight at contact, hips upright. Video
///    checklist 6 errors (items 1, 2, 5, 15, 17 x2); estimate 3.2, range
///    0.8 to 5.7: inconclusive.
/// B: single-view frontal: checklist only, no estimate (sagittal items
///    estimated or not measurable).
/// C: unable to assess: foot landmarks below the confidence gate during the
///    landing.
/// D: below the cut-off, two-view. Soft, well-flexed landing with slight
///    knee valgus. Video checklist 3 errors (items 15, 17 x2); estimate 1.8,
///    range 0.0 to 4.3.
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
      trunkLeanIcDeg: 12,
      trunkLeanPeakDeg: 40,
      stanceWidthRatio: 0.88,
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
      icValgusDeg: 6,
      peakValgusDeg: 8,
      trunkLeanIcDeg: 13,
      trunkLeanPeakDeg: 50,
      stanceWidthRatio: 1.0,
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
