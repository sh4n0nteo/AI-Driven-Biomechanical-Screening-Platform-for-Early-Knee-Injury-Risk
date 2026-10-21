import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';

/// Illustrative reference bands (not literature values; labelled as such).
const (double, double) _kneeBand = (60, 100);
const (double, double) _fppaBand = (-5, 8);

/// The frames the landing-phase charts show: a little before IC to a while
/// after KFmax, within the [n] frames of the series.
(int, int) landingWindow(LandingEvents events, int n) =>
    (math.max(0, events.icFrame - 6), math.min(n - 1, events.kfmaxFrame + 18));

/// Knee flexion and FPPA over the landing phase, with IC/KFmax markers.
/// The cursor follows the player, and tapping or dragging the chart moves
/// the player: one shared playhead.
class CurvesCard extends StatelessWidget {
  const CurvesCard({super.key, required this.series, required this.events, required this.controller});

  final KinematicSeries series;
  final LandingEvents events;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final (start, end) = landingWindow(events, series.kneeFlexionLeft.length);
    final charts = [
      _Chart(
        title: S.curveKnee,
        left: series.kneeFlexionLeft,
        right: series.kneeFlexionRight,
        start: start,
        end: end,
        events: events,
        band: _kneeBand,
        controller: controller,
        estimated: series.kneeFlexionBasis == MeasurementBasis.estimated,
      ),
      _Chart(
        title: S.curveFppa,
        left: series.fppaLeft,
        right: series.fppaRight,
        start: start,
        end: end,
        events: events,
        band: _fppaBand,
        controller: controller,
      ),
    ];
    return AppCard(
      title: S.curvesTitle,
      subtitle: S.curvesSubtitle,
      trailing: const _Legend(),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 900
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: charts[0]),
                  const SizedBox(width: Space.x8),
                  Expanded(child: charts[1]),
                ],
              )
            : Column(
                children: [
                  charts[0],
                  const SizedBox(height: Space.x8),
                  charts[1],
                ],
              ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget line(String label, Color color, bool dashed) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size(22, 10),
          painter: _LineSwatch(color: color, dashed: dashed),
        ),
        const SizedBox(width: Space.x1 + 2),
        Text(label, style: TypeScale.caption.copyWith(color: p.textSecondary)),
      ],
    );
    return Wrap(
      spacing: Space.x4,
      runSpacing: Space.x1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        line(S.left, p.seriesLeft, false),
        line(S.right, p.seriesRight, true),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 14, height: 10, color: p.referenceBand),
            const SizedBox(width: Space.x1 + 2),
            Text(S.illustrativeRange, style: TypeScale.caption.copyWith(color: p.textSecondary)),
          ],
        ),
      ],
    );
  }
}

class _LineSwatch extends CustomPainter {
  _LineSwatch({required this.color, required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    final y = size.height / 2;
    if (!dashed) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, size.width), y), paint);
    }
  }

  @override
  bool shouldRepaint(_LineSwatch old) => old.color != color || old.dashed != dashed;
}

class _Chart extends StatelessWidget {
  const _Chart({
    required this.title,
    required this.left,
    required this.right,
    required this.start,
    required this.end,
    required this.events,
    required this.band,
    required this.controller,
    this.estimated = false,
  });

  final String title;
  final List<double> left;
  final List<double> right;
  final int start;
  final int end;
  final LandingEvents events;
  final (double, double) band;
  final PlaybackController controller;
  final bool estimated;

  String _pct(int frame) => '${((frame - start) / (end - start) * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final window = [for (var f = start; f <= end; f++) f];
    // NaN = not measured on that frame or leg (e.g. the far leg in two-view, D-009).
    double peak(List<double> s) => window.map((f) => s[f]).where((v) => v.isFinite).fold(double.nan, _nanMax);
    final peakL = peak(left);
    final peakR = peak(right);
    final summary = S.curveSummary(
      title,
      degrees(peakL),
      degrees(peakR),
      _pct(events.icFrame),
      _pct(events.kfmaxFrame),
    );

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final f = controller.frame;
        final inWindow = f >= start && f <= end;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: Space.x2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(title, style: TypeScale.bodyStrong.copyWith(color: p.textPrimary)),
                      if (estimated)
                        const AppChip(label: S.lessEstimated, dense: true, tooltip: S.lessEstimatedTooltip),
                    ],
                  ),
                ),
                if (inWindow)
                  Text(
                    '${S.leftShort} ${degrees(left[f])}   ${S.rightShort} ${degrees(right[f])}',
                    style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
                  ),
              ],
            ),
            const SizedBox(height: Space.x3),
            Semantics(
              label: summary,
              excludeSemantics: true,
              child: LayoutBuilder(
                builder: (context, c) {
                  const plotLeft = 40.0;
                  void seek(double dx) {
                    final t = ((dx - plotLeft) / (c.maxWidth - plotLeft)).clamp(0.0, 1.0);
                    controller
                      ..pause()
                      ..seek(start + (t * (end - start)).round());
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => seek(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.precise,
                      child: CustomPaint(
                        size: Size(c.maxWidth, 220),
                        painter: _ChartPainter(
                          left: left,
                          right: right,
                          start: start,
                          end: end,
                          icFrame: events.icFrame,
                          kfmaxFrame: events.kfmaxFrame,
                          cursor: inWindow ? f : null,
                          band: band,
                          plotLeft: plotLeft,
                          palette: p,
                          labelStyle: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
                          markerStyle: TypeScale.monoLabel.copyWith(color: p.textSecondary),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.left,
    required this.right,
    required this.start,
    required this.end,
    required this.icFrame,
    required this.kfmaxFrame,
    required this.cursor,
    required this.band,
    required this.plotLeft,
    required this.palette,
    required this.labelStyle,
    required this.markerStyle,
  });

  final List<double> left;
  final List<double> right;
  final int start;
  final int end;
  final int icFrame;
  final int kfmaxFrame;
  final int? cursor;
  final (double, double) band;
  final double plotLeft;
  final AppPalette palette;
  final TextStyle labelStyle;
  final TextStyle markerStyle;

  static const double _top = 18;
  static const double _bottom = 22;

  void _text(Canvas canvas, String s, Offset at, TextStyle style, {bool alignRight = false, bool centre = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignRight ? at.dx - tp.width : (centre ? at.dx - tp.width / 2 : at.dx);
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final plot = Rect.fromLTRB(plotLeft, _top, size.width, size.height - _bottom);

    // Nice y range covering both series and the band.
    final values = [
      for (var f = start; f <= end; f++) ...[left[f], right[f]],
      band.$1,
      band.$2,
    ].where((v) => v.isFinite).toList();
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    final step = _niceStep((hi - lo) / 4);
    lo = (lo / step).floor() * step;
    hi = (hi / step).ceil() * step;

    double x(num frame) => plot.left + (frame - start) / (end - start) * plot.width;
    double y(double v) => plot.bottom - (v - lo) / (hi - lo) * plot.height;

    // Reference band.
    canvas.drawRect(Rect.fromLTRB(plot.left, y(band.$2), plot.right, y(band.$1)), Paint()..color = p.referenceBand);

    // Grid and y labels.
    final grid = Paint()
      ..color = p.border
      ..strokeWidth = 1;
    for (var v = lo; v <= hi + 1e-9; v += step) {
      canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), grid);
      _text(canvas, '${v.round()}${S.unitDegrees}', Offset(plot.left - 6, y(v)), labelStyle, alignRight: true);
    }

    // X ticks as % of the landing phase.
    for (final pct in [0, 25, 50, 75, 100]) {
      final px = plot.left + pct / 100 * plot.width;
      canvas.drawLine(Offset(px, plot.bottom), Offset(px, plot.bottom + 4), grid);
      _text(canvas, '$pct%', Offset(px, plot.bottom + 13), labelStyle, centre: true);
    }

    // Event markers.
    for (final (frame, label) in [(icFrame, S.markerIc), (kfmaxFrame, S.markerKfmax)]) {
      final px = x(frame);
      for (var dy = plot.top; dy < plot.bottom; dy += 6) {
        canvas.drawLine(
          Offset(px, dy),
          Offset(px, math.min(dy + 3, plot.bottom)),
          Paint()
            ..color = p.textSecondary
            ..strokeWidth = 1,
        );
      }
      _text(canvas, label.toUpperCase(), Offset(px + 4, plot.top - 9), markerStyle);
    }

    // Series: left solid, right dashed (distinguishable without colour).
    // A NaN frame breaks the line instead of drawing through it.
    Path series(List<double> s) {
      final path = Path();
      var pen = false;
      for (var f = start; f <= end; f++) {
        if (!s[f].isFinite) {
          pen = false;
        } else if (pen) {
          path.lineTo(x(f), y(s[f]));
        } else {
          path.moveTo(x(f), y(s[f]));
          pen = true;
        }
      }
      return path;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(series(left), stroke..color = p.seriesLeft);
    final rightPath = series(right);
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = p.seriesRight;
    for (final metric in rightPath.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 5), dashPaint);
      }
    }

    // Cursor synced with the player.
    final c = cursor;
    if (c != null) {
      final px = x(c);
      canvas.drawLine(
        Offset(px, plot.top),
        Offset(px, plot.bottom),
        Paint()
          ..color = p.accentText
          ..strokeWidth = 1.5,
      );
      if (left[c].isFinite) canvas.drawCircle(Offset(px, y(left[c])), 4, Paint()..color = p.seriesLeft);
      if (right[c].isFinite) canvas.drawCircle(Offset(px, y(right[c])), 4, Paint()..color = p.seriesRight);
    }
  }

  static double _niceStep(double raw) {
    if (raw <= 0) return 1;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final norm = raw / mag;
    final nice = norm <= 1
        ? 1
        : norm <= 2
        ? 2
        : norm <= 5
        ? 5
        : 10;
    return nice * mag;
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.cursor != cursor || old.left != left || old.palette != palette || old.start != start;
}

double _nanMax(double a, double b) => a.isNaN ? b : math.max(a, b);
