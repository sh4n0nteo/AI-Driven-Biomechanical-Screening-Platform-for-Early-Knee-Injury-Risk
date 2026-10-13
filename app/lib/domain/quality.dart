/// Landmark quality report and the confidence gate (requirement FR10).
library;

import 'capture.dart';
import 'pose.dart';
import 'screening_config.dart';

/// Landmarks grouped the way results are explained to a user.
enum JointGroup {
  head([PoseLandmark.nose, PoseLandmark.leftEye, PoseLandmark.rightEye]),
  shoulders([PoseLandmark.leftShoulder, PoseLandmark.rightShoulder]),
  hips([PoseLandmark.leftHip, PoseLandmark.rightHip]),
  knees([PoseLandmark.leftKnee, PoseLandmark.rightKnee]),
  ankles([PoseLandmark.leftAnkle, PoseLandmark.rightAnkle]),
  feet([
    PoseLandmark.leftHeel,
    PoseLandmark.rightHeel,
    PoseLandmark.leftFootIndex,
    PoseLandmark.rightFootIndex,
  ]);

  const JointGroup(this.landmarks);

  final List<PoseLandmark> landmarks;

  /// Groups the screening depends on. Head confidence is reported but never
  /// blocks a result.
  bool get gated => this != JointGroup.head;
}

/// Why a trial could not be assessed (or why confidence was reduced).
enum QualityReasonCode { lowLandmarkConfidence, landingNotDetected }

/// A run of consecutive frames where a joint group was below the gate.
class LowConfidenceSpan {
  const LowConfidenceSpan({
    required this.group,
    required this.view,
    required this.startFrame,
    required this.endFrame,
    required this.minConfidence,
  });

  final JointGroup group;
  final CameraView view;
  final int startFrame;

  /// Inclusive.
  final int endFrame;
  final double minConfidence;

  int get frameCount => endFrame - startFrame + 1;
}

class QualityReport {
  const QualityReport({
    required this.groupConfidence,
    required this.framesAnalysed,
    required this.framesTotal,
    required this.fps,
    required this.reasons,
    required this.spans,
  });

  /// Mean visibility per joint group across all frames and views (0..1).
  final Map<JointGroup, double> groupConfidence;

  /// Frames in which every gated landmark cleared the gate.
  final int framesAnalysed;
  final int framesTotal;
  final double fps;
  final List<QualityReasonCode> reasons;
  final List<LowConfidenceSpan> spans;

  bool get passed => reasons.isEmpty;

  /// Lowest gated group confidence; drives the confidence band.
  double get minimumGroupConfidence => groupConfidence.entries
      .where((e) => e.key.gated)
      .map((e) => e.value)
      .fold(1.0, (a, b) => a < b ? a : b);

  QualityReport withReason(QualityReasonCode code) => QualityReport(
    groupConfidence: groupConfidence,
    framesAnalysed: framesAnalysed,
    framesTotal: framesTotal,
    fps: fps,
    reasons: [...reasons, code],
    spans: spans,
  );
}

double _groupVisibility(LandmarkSequence s, int f, JointGroup g) =>
    g.landmarks.map((l) => s.visibility(f, l)).fold(1.0, (a, b) => a < b ? a : b);

/// Runs the confidence gate over every view.
QualityReport assessQuality(PoseData pose) {
  final views = [pose.frontal, ?pose.sagittal];
  final n = pose.frameCount;
  final sums = {for (final g in JointGroup.values) g: 0.0};
  var samples = 0;
  final spans = <LowConfidenceSpan>[];
  var framesAnalysed = 0;

  for (var f = 0; f < n; f++) {
    var frameOk = true;
    for (final s in views) {
      for (final g in JointGroup.values) {
        final v = _groupVisibility(s, f, g);
        sums[g] = sums[g]! + v;
        if (g.gated && v < landmarkConfidenceGate) frameOk = false;
      }
      samples++;
    }
    if (frameOk) framesAnalysed++;
  }

  for (final s in views) {
    for (final g in JointGroup.values.where((g) => g.gated)) {
      int? start;
      var minConf = 1.0;
      for (var f = 0; f <= n; f++) {
        final low = f < n && _groupVisibility(s, f, g) < landmarkConfidenceGate;
        if (low) {
          start ??= f;
          final v = _groupVisibility(s, f, g);
          if (v < minConf) minConf = v;
        } else if (start != null) {
          if (f - start >= gateMinConsecutiveFrames) {
            spans.add(
              LowConfidenceSpan(
                group: g,
                view: s.view,
                startFrame: start,
                endFrame: f - 1,
                minConfidence: minConf,
              ),
            );
          }
          start = null;
          minConf = 1.0;
        }
      }
    }
  }

  return QualityReport(
    groupConfidence: {for (final g in JointGroup.values) g: samples == 0 ? 0 : sums[g]! / samples},
    framesAnalysed: framesAnalysed,
    framesTotal: n,
    fps: pose.fps,
    reasons: spans.isEmpty ? const [] : const [QualityReasonCode.lowLandmarkConfidence],
    spans: spans,
  );
}
