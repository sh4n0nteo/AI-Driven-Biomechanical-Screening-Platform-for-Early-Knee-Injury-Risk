import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import 'presentation.dart' show landmarkConfidenceGate;

/// Bones of the 33-landmark topology drawn by the player.
const List<(PoseLandmark, PoseLandmark)> skeletonBones = [
  (PoseLandmark.leftShoulder, PoseLandmark.rightShoulder),
  (PoseLandmark.leftHip, PoseLandmark.rightHip),
  (PoseLandmark.leftShoulder, PoseLandmark.leftHip),
  (PoseLandmark.rightShoulder, PoseLandmark.rightHip),
  (PoseLandmark.leftShoulder, PoseLandmark.leftElbow),
  (PoseLandmark.leftElbow, PoseLandmark.leftWrist),
  (PoseLandmark.rightShoulder, PoseLandmark.rightElbow),
  (PoseLandmark.rightElbow, PoseLandmark.rightWrist),
  (PoseLandmark.leftHip, PoseLandmark.leftKnee),
  (PoseLandmark.leftKnee, PoseLandmark.leftAnkle),
  (PoseLandmark.rightHip, PoseLandmark.rightKnee),
  (PoseLandmark.rightKnee, PoseLandmark.rightAnkle),
  (PoseLandmark.leftAnkle, PoseLandmark.leftHeel),
  (PoseLandmark.leftHeel, PoseLandmark.leftFootIndex),
  (PoseLandmark.leftAnkle, PoseLandmark.leftFootIndex),
  (PoseLandmark.rightAnkle, PoseLandmark.rightHeel),
  (PoseLandmark.rightHeel, PoseLandmark.rightFootIndex),
  (PoseLandmark.rightAnkle, PoseLandmark.rightFootIndex),
];

const Set<PoseLandmark> _leftSide = {
  PoseLandmark.leftShoulder,
  PoseLandmark.leftElbow,
  PoseLandmark.leftWrist,
  PoseLandmark.leftHip,
  PoseLandmark.leftKnee,
  PoseLandmark.leftAnkle,
  PoseLandmark.leftHeel,
  PoseLandmark.leftFootIndex,
};

/// Draws one frame of a landmark sequence, fitted into the canvas with the
/// image aspect ratio preserved. Left limbs solid, right limbs lighter, so
/// sides differ by more than colour (WCAG 1.4.1). Low-visibility landmarks
/// are drawn dashed-hollow so missing data is visible, not hidden.
class SkeletonPainter extends CustomPainter {
  SkeletonPainter({
    required this.sequence,
    required this.frame,
    required this.left,
    required this.right,
    required this.floor,
    required this.lowConfidence,
    this.ring = const {},
    this.ringColor,
  });

  final LandmarkSequence sequence;
  final int frame;
  final Color left;
  final Color right;
  final Color floor;
  final Color lowConfidence;

  /// Joints ringed in [ringColor]: the knees at a flagged event, or the joints
  /// of the LESS item in focus. Nothing is ringed when [ringColor] is null.
  final Set<PoseLandmark> ring;
  final Color? ringColor;

  /// Movement bounds (in image pixels) over the whole clip, cached per
  /// sequence. Fitting these, rather than the full camera frame, keeps the
  /// athlete large and the scale constant from frame to frame.
  static final Expando<Rect> _bounds = Expando();

  static Rect _boundsOf(LandmarkSequence s) => _bounds[s] ??= () {
    var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
    for (final f in s.frames) {
      for (final l in f.landmarks) {
        final x = l.x * s.imageWidth;
        final y = l.y * s.imageHeight;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
    final r = Rect.fromLTRB(minX, minY, maxX, maxY);
    return r.inflate(r.longestSide * 0.06);
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = _boundsOf(sequence);
    final scale = (size.width / bounds.width) < (size.height / bounds.height)
        ? size.width / bounds.width
        : size.height / bounds.height;
    final origin = Offset(
      (size.width - bounds.width * scale) / 2 - bounds.left * scale,
      (size.height - bounds.height * scale) / 2 - bounds.top * scale,
    );
    Offset at(PoseLandmark l) {
      final p = sequence.frames[frame][l];
      return origin + Offset(p.x * sequence.imageWidth * scale, p.y * sequence.imageHeight * scale);
    }

    // Floor line under the lowest foot point over the whole clip.
    var floorY = 0.0;
    for (final f in sequence.frames) {
      for (final l in [
        PoseLandmark.leftHeel,
        PoseLandmark.rightHeel,
        PoseLandmark.leftFootIndex,
        PoseLandmark.rightFootIndex,
      ]) {
        if (f[l].y > floorY) floorY = f[l].y;
      }
    }
    final fy = origin.dy + floorY * sequence.imageHeight * scale + 2;
    final floorLeft = origin.dx + bounds.left * scale;
    final w = bounds.width * scale;
    canvas.drawLine(
      Offset(floorLeft, fy),
      Offset(floorLeft + w, fy),
      Paint()
        ..color = floor
        ..strokeWidth = 1,
    );

    final stroke = (w / 120).clamp(2.0, 4.0);
    // Frames or landmarks the pose model did not produce (NaN) are not drawn.
    bool known(PoseLandmark l) {
      final p = sequence.frames[frame][l];
      return p.x.isFinite && p.y.isFinite;
    }

    for (final (a, b) in skeletonBones) {
      if (!known(a) || !known(b)) continue;
      final lowVis =
          sequence.visibility(frame, a) < landmarkConfidenceGate ||
          sequence.visibility(frame, b) < landmarkConfidenceGate;
      final paint = Paint()
        ..color = lowVis ? lowConfidence : (_leftSide.contains(a) ? left : right)
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(at(a), at(b), paint);
    }

    // Head: a circle through nose and ears.
    if (known(PoseLandmark.nose) && known(PoseLandmark.leftEar) && known(PoseLandmark.rightEar)) {
      final nose = at(PoseLandmark.nose);
      final earL = at(PoseLandmark.leftEar);
      final earR = at(PoseLandmark.rightEar);
      final headCentre = Offset((earL.dx + earR.dx) / 2, (earL.dy + earR.dy + nose.dy) / 3);
      final headR = ((earL - earR).distance / 2).clamp(stroke * 3, double.infinity);
      canvas.drawCircle(
        headCentre,
        headR,
        Paint()
          ..color = left
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }

    for (final l in PoseLandmark.values.skip(11)) {
      if (!known(l)) continue;
      final p = at(l);
      final vis = sequence.visibility(frame, l);
      final r = stroke * 1.1;
      if (vis < landmarkConfidenceGate) {
        canvas.drawCircle(
          p,
          r + 1,
          Paint()
            ..color = lowConfidence
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      } else {
        canvas.drawCircle(p, r, Paint()..color = _leftSide.contains(l) ? left : right);
      }
    }

    if (ringColor case final color?) {
      for (final l in ring.where(known)) {
        canvas.drawCircle(
          at(l),
          stroke * 3.2,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(SkeletonPainter old) =>
      old.frame != frame ||
      old.sequence != sequence ||
      old.left != left ||
      old.ring != ring ||
      old.ringColor != ringColor;
}
