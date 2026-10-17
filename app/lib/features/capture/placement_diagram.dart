import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';

/// Top-down camera placement for a capture configuration: the box, the
/// landing spot, and each camera with its field of view.
///
/// Seen from above with the box at the top: the participant lands facing the
/// front camera (bottom), so their RIGHT is the screen's LEFT. The side camera
/// is drawn on the side chosen in capture setup (D-023 a); until a side is
/// chosen it is drawn on the screen's right (the participant's left), unlabelled.
class PlacementDiagram extends StatelessWidget {
  const PlacementDiagram({super.key, required this.config, this.sideCamera});

  final CaptureConfig config;
  final ParticipantSide? sideCamera;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: CustomPaint(
        painter: _PlacementPainter(
          config: config,
          sideCamera: sideCamera,
          line: p.markNeutral,
          ink: p.textPrimary,
          fill: p.subtle,
          labelStyle: TypeScale.monoLabel.copyWith(color: p.textSecondary),
        ),
      ),
    );
  }
}

class _PlacementPainter extends CustomPainter {
  _PlacementPainter({
    required this.config,
    required this.sideCamera,
    required this.line,
    required this.ink,
    required this.fill,
    required this.labelStyle,
  });

  final CaptureConfig config;
  final ParticipantSide? sideCamera;
  final Color line;
  final Color ink;
  final Color fill;
  final TextStyle labelStyle;

  void _label(Canvas canvas, String text, Offset at, {bool centre = true}) {
    final tp = TextPainter(
      text: TextSpan(text: text.toUpperCase(), style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, centre ? at - Offset(tp.width / 2, tp.height / 2) : at);
  }

  void _camera(Canvas canvas, Offset at, double facing, double reach) {
    // Field of view: a 40 degree cone toward the landing spot.
    const half = 20 * math.pi / 180;
    final cone = Path()
      ..moveTo(at.dx, at.dy)
      ..lineTo(at.dx + reach * math.cos(facing - half), at.dy + reach * math.sin(facing - half))
      ..lineTo(at.dx + reach * math.cos(facing + half), at.dy + reach * math.sin(facing + half))
      ..close();
    canvas.drawPath(cone, Paint()..color = fill);
    canvas.drawPath(
      cone,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(facing);
    canvas.drawRect(const Rect.fromLTWH(-14, -7, 14, 14), Paint()..color = ink);
    canvas.drawRect(const Rect.fromLTWH(0, -4, 5, 8), Paint()..color = ink);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // Box at the back, landing spot ahead of it.
    final box = Rect.fromCenter(center: Offset(w * 0.42, h * 0.18), width: w * 0.16, height: h * 0.16);
    canvas.drawRect(box, stroke);
    _label(canvas, S.diagramBox, box.center);
    final landing = Offset(w * 0.42, h * 0.5);
    for (var a = 0.0; a < 2 * math.pi; a += math.pi / 8) {
      canvas.drawArc(Rect.fromCircle(center: landing, radius: h * 0.11), a, math.pi / 14, false, stroke);
    }
    canvas.drawCircle(landing, 3, Paint()..color = ink);
    canvas.drawLine(box.bottomCenter + const Offset(0, 4), landing - Offset(0, h * 0.13), stroke);
    // Participant's right = screen left (they face the front camera).
    final sideOnScreenLeft = sideCamera == ParticipantSide.right;
    final labelSide = config == CaptureConfig.twoView && !sideOnScreenLeft ? -1 : 1;
    _label(canvas, S.diagramLanding, landing + Offset(labelSide * (h * 0.2 + 20), 0));

    // Front camera, facing the athlete.
    final front = Offset(w * 0.42, h * 0.92);
    _camera(canvas, front, -math.pi / 2, h * 0.36);
    _label(canvas, S.diagramCameraFront, front + Offset(w * 0.1, -4));

    if (config == CaptureConfig.twoView) {
      // Side camera square to the frontal one, on the chosen side.
      final side = Offset(sideOnScreenLeft ? w * 0.1 : w * 0.9, h * 0.5);
      _camera(canvas, side, sideOnScreenLeft ? 0 : math.pi, w * 0.36);
      _label(canvas, S.diagramCameraSide, side + Offset(sideOnScreenLeft ? 4 : -4, -h * 0.16));
      final chosen = sideCamera;
      if (chosen != null) {
        _label(canvas, S.diagramSideOf(chosen), side + Offset(sideOnScreenLeft ? 4 : -4, h * 0.16));
      }
    }
  }

  @override
  bool shouldRepaint(_PlacementPainter old) =>
      old.config != config || old.sideCamera != sideCamera || old.line != line || old.ink != ink;
}
