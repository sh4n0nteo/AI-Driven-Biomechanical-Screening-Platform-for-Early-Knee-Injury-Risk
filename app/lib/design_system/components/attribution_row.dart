import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../icons.dart';
import '../theme.dart';
import '../tokens.dart';
import 'measure.dart';

/// One signed feature attribution: plain-language observation, the measured
/// value, and a diverging bar centred on zero.
///
/// Direction is encoded three ways so it never depends on colour: bar side
/// (right = toward elevated, left = toward not flagged), the signed number,
/// and an arrow glyph.
///
/// Uses a LayoutBuilder for its narrow layout, so do not place it inside
/// IntrinsicHeight/IntrinsicWidth (LayoutBuilder cannot report intrinsic sizes).
class AttributionRow extends StatefulWidget {
  const AttributionRow({
    super.key,
    required this.sentence,
    required this.value,
    required this.attribution,
    required this.maxAbsAttribution,
    this.unit,
    this.rank,
    this.onTap,
    this.grow,
  });

  /// Describes what was observed, never cause ("Knees moved inward at IC").
  final String sentence;
  final String value;
  final String? unit;

  /// Signed contribution in points of estimated score.
  final double attribution;

  /// Largest |attribution| in the list; sets the bar scale.
  final double maxAbsAttribution;
  final int? rank;
  final VoidCallback? onTap;

  /// 0..1: the bar grows out from the zero axis and the number counts up with
  /// it (D-033). Null: drawn at rest. Semantics always read the final value.
  final Animation<double>? grow;

  @override
  State<AttributionRow> createState() => _AttributionRowState();
}

class _AttributionRowState extends State<AttributionRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final positive = widget.attribution >= 0;
    // Only "toward elevated" carries the risk colour; the other direction is a
    // neutral mark, so the list never paints anything as reassuring green.
    final dirColor = positive ? p.elevated : p.markNeutral;
    final numberColor = positive ? p.elevated : p.textSecondary;
    String signedAt(double g) =>
        '${positive ? '+' : '−'}${(widget.attribution.abs() * g).toStringAsFixed(2)}';
    final signed = signedAt(1);
    final grow = widget.grow ?? kAlwaysCompleteAnimation;
    final direction = positive ? S.raisesEstimate : S.lowersEstimate;
    final fraction = widget.maxAbsAttribution == 0
        ? 0.0
        : (widget.attribution.abs() / widget.maxAbsAttribution).clamp(0.0, 1.0);

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.sentence, style: TypeScale.body.copyWith(color: p.textPrimary)),
        const SizedBox(height: 2),
        MeasureText(
          value: widget.value,
          unit: widget.unit,
          style: TypeScale.small.copyWith(color: p.textSecondary, fontWeight: TypeScale.medium),
        ),
      ],
    );

    final bar = _DivergingBar(
      grow: grow,
      fraction: fraction,
      positive: positive,
      color: dirColor,
      axis: p.borderStrong,
      track: p.subtle,
    );

    // Min width keeps the column aligned across rows; it can grow for long values.
    final number = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 64),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Icon(positive ? AppIcons.raisesEstimate : AppIcons.lowersEstimate, size: 14, color: numberColor),
          const SizedBox(width: 2),
          AnimatedBuilder(
            animation: grow,
            builder: (_, _) =>
                Text(signedAt(grow.value), style: TypeScale.smallStrong.tabular.copyWith(color: numberColor)),
          ),
        ],
      ),
    );

    final row = LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 520;
        final rank = widget.rank == null
            ? null
            : SizedBox(
                width: 24,
                child: Text(
                  '${widget.rank}',
                  style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
                ),
              );
        if (narrow) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ?rank,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    text,
                    const SizedBox(height: Space.x2),
                    Row(
                      children: [
                        Expanded(child: bar),
                        const SizedBox(width: Space.x2),
                        number,
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return Row(
          children: [
            ?rank,
            Expanded(child: text),
            const SizedBox(width: Space.x4),
            SizedBox(width: 168, child: bar),
            const SizedBox(width: Space.x3),
            number,
          ],
        );
      },
    );

    return Semantics(
      label:
          '${widget.sentence}. ${widget.value}${widget.unit == null ? '' : ' ${widget.unit}'}. '
          '$direction, $signed.',
      excludeSemantics: true,
      button: widget.onTap != null,
      // Keyboard reachable like the LESS rows: Tab focuses, Enter/Space seeks.
      child: FocusableActionDetector(
        enabled: widget.onTap != null,
        mouseCursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: context.motion(Motion.fast),
            curve: Motion.standard,
            // Minus the ring width, so the always-present border adds no size.
            padding: const EdgeInsets.symmetric(
              horizontal: Space.x2 - Borders.focusRing,
              vertical: Space.x3 - 2 - Borders.focusRing,
            ),
            decoration: BoxDecoration(
              color: _hovered ? p.subtle : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(
                color: _focused ? p.focusRing : Colors.transparent,
                width: Borders.focusRing,
              ),
            ),
            child: row,
          ),
        ),
      ),
    );
  }
}

class _DivergingBar extends StatelessWidget {
  const _DivergingBar({
    required this.grow,
    required this.fraction,
    required this.positive,
    required this.color,
    required this.axis,
    required this.track,
  });

  final Animation<double> grow;
  final double fraction;
  final bool positive;
  final Color color;
  final Color axis;
  final Color track;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 16,
    child: CustomPaint(
      painter: _DivergingBarPainter(
        grow: grow,
        fraction: fraction,
        positive: positive,
        color: color,
        axis: axis,
        track: track,
      ),
    ),
  );
}

class _DivergingBarPainter extends CustomPainter {
  _DivergingBarPainter({
    required this.grow,
    required this.fraction,
    required this.positive,
    required this.color,
    required this.axis,
    required this.track,
  }) : super(repaint: grow);

  final Animation<double> grow;
  final double fraction;
  final bool positive;
  final Color color;
  final Color axis;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.width / 2;
    final barH = 8.0;
    final top = (size.height - barH) / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, top, size.width, barH), const Radius.circular(Radii.mark)),
      Paint()..color = track,
    );
    final len = mid * fraction * grow.value;
    final rect = positive ? Rect.fromLTWH(mid, top, len, barH) : Rect.fromLTWH(mid - len, top, len, barH);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(Radii.mark)),
      Paint()..color = color,
    );
    canvas.drawLine(
      Offset(mid, 0),
      Offset(mid, size.height),
      Paint()
        ..color = axis
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_DivergingBarPainter old) =>
      old.grow != grow || old.fraction != fraction || old.positive != positive || old.color != color;
}

/// Legend explaining bar direction; sits above a list of [AttributionRow]s.
class AttributionLegend extends StatelessWidget {
  const AttributionLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget item(IconData icon, Color c, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(Radii.mark)),
        ),
        const SizedBox(width: Space.x1 + 2),
        Icon(icon, size: 14, color: c),
        const SizedBox(width: Space.x1),
        Text(label, style: TypeScale.caption.copyWith(color: p.textSecondary)),
      ],
    );
    return Wrap(
      spacing: Space.x4,
      runSpacing: Space.x1,
      children: [
        item(AppIcons.lowersEstimate, p.markNeutral, S.lowersEstimate),
        item(AppIcons.raisesEstimate, p.elevated, S.raisesEstimate),
      ],
    );
  }
}
