import 'package:flutter/material.dart';

import '../theme.dart';
import '../tokens.dart';

/// A horizontal 0..[max] scale with an estimate (filled point), its range
/// (whisker with end caps) and a labelled cut-off line. Plain numbers in, so
/// the design system stays free of domain types. The whole figure is one
/// semantics node with [semanticLabel]; the numbers are also written as text
/// next to it by the caller, so nothing depends on reading the drawing.
class ScoreScale extends StatelessWidget {
  const ScoreScale({
    super.key,
    required this.max,
    required this.estimate,
    required this.lower,
    required this.upper,
    required this.cutoff,
    required this.cutoffLabel,
    required this.semanticLabel,
  });

  final int max;
  final double estimate;
  final double lower;
  final double upper;
  final int cutoff;
  final String cutoffLabel;
  final String semanticLabel;

  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _ScalePainter(
            max: max,
            estimate: estimate,
            lower: lower,
            upper: upper,
            cutoff: cutoff,
            cutoffLabel: cutoffLabel,
            axis: p.borderStrong,
            ink: p.textPrimary,
            muted: p.textSecondary,
            cutoffColor: p.elevated,
            tick: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
            label: TypeScale.caption.copyWith(color: p.textPrimary, fontWeight: TypeScale.medium),
          ),
        ),
      ),
    );
  }
}

class _ScalePainter extends CustomPainter {
  _ScalePainter({
    required this.max,
    required this.estimate,
    required this.lower,
    required this.upper,
    required this.cutoff,
    required this.cutoffLabel,
    required this.axis,
    required this.ink,
    required this.muted,
    required this.cutoffColor,
    required this.tick,
    required this.label,
  });

  final int max;
  final double estimate;
  final double lower;
  final double upper;
  final int cutoff;
  final String cutoffLabel;
  final Color axis;
  final Color ink;
  final Color muted;
  final Color cutoffColor;
  final TextStyle tick;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 8.0;
    const axisY = 34.0;
    final w = size.width - 2 * pad;
    double x(double v) => pad + w * (v / max);

    TextPainter text(String s, TextStyle style) => TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
    )..layout();

    // Axis with a tick and number every 5 points (and at the ends).
    final axisPaint = Paint()
      ..color = axis
      ..strokeWidth = 1;
    canvas.drawLine(Offset(x(0), axisY), Offset(x(max.toDouble()), axisY), axisPaint);
    for (var v = 0; v <= max; v++) {
      final major = v % 5 == 0 || v == max;
      canvas.drawLine(
        Offset(x(v.toDouble()), axisY),
        Offset(x(v.toDouble()), axisY + (major ? 5 : 3)),
        axisPaint,
      );
      if (major) {
        final t = text('$v', tick);
        t.paint(canvas, Offset((x(v.toDouble()) - t.width / 2).clamp(0, size.width - t.width), axisY + 7));
      }
    }

    // Cut-off: a labelled vertical line through the axis.
    final cx = x(cutoff.toDouble());
    canvas.drawLine(
      Offset(cx, 14),
      Offset(cx, axisY + 5),
      Paint()
        ..color = cutoffColor
        ..strokeWidth = 2,
    );
    final cl = text(cutoffLabel, label);
    cl.paint(canvas, Offset((cx - cl.width / 2).clamp(0, size.width - cl.width), 0));

    // Range whisker with end caps, then the estimate on top.
    const wy = axisY - 10;
    final whisker = Paint()
      ..color = ink
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square;
    canvas
      ..drawLine(Offset(x(lower), wy), Offset(x(upper), wy), whisker)
      ..drawLine(Offset(x(lower), wy - 5), Offset(x(lower), wy + 5), whisker)
      ..drawLine(Offset(x(upper), wy - 5), Offset(x(upper), wy + 5), whisker)
      ..drawCircle(Offset(x(estimate), wy), 5.5, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_ScalePainter old) =>
      old.estimate != estimate ||
      old.lower != lower ||
      old.upper != upper ||
      old.cutoff != cutoff ||
      old.max != max ||
      old.ink != ink ||
      old.cutoffLabel != cutoffLabel;
}
