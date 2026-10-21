import 'dart:typed_data';
import 'dart:ui' show PathMetric, PointMode;

import 'package:flutter/material.dart';

import '../theme.dart';
import '../tokens.dart';

/// Paints a dashed rounded-rect border. The dash is itself a signal: it marks
/// "insufficient quality" and "not measurable", so those states never rely on
/// colour alone.
class DashedBorderPainter extends CustomPainter {
  const DashedBorderPainter({
    required this.color,
    this.radius = Radii.control,
    this.dash = 4,
    this.gap = 3,
    this.strokeWidth = 1,
  });

  final Color color;
  final double radius;
  final double dash;
  final double gap;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, inset, size.width - strokeWidth, size.height - strokeWidth),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final path = Path()..addRRect(rrect);
    for (final PathMetric metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter old) =>
      old.color != color || old.radius != radius || old.dash != dash || old.gap != gap;
}

/// A 2px rule down the left edge. Marks selection and callout tone without a
/// translucent tint. Painted (not a one-sided Border) because Flutter cannot
/// combine non-uniform borders with rounded corners.
class AccentBarPainter extends CustomPainter {
  const AccentBarPainter({required this.color, this.width = 2});

  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Rect.fromLTWH(0, 0, width, size.height), Paint()..color = color);

  @override
  bool shouldRepaint(AccentBarPainter old) => old.color != color || old.width != width;
}

enum AppCardTone { surface, subtle }

/// Content container: 1px border, sharp 4px corners, no shadow.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.subtitleView,
    this.trailing,
    this.padding = const EdgeInsets.all(Space.x5),
    this.tone = AppCardTone.surface,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;

  /// Rendered as a small uppercase section label.
  final String? title;
  final String? subtitle;

  /// In place of [subtitle], for a line that changes on its own (a counter),
  /// so only it rebuilds.
  final Widget? subtitleView;
  final Widget? trailing;
  final EdgeInsets padding;
  final AppCardTone tone;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasHeader = title != null || trailing != null;
    final content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasHeader) ...[
            _CardHeader(title: title, subtitle: subtitle, subtitleView: subtitleView, trailing: trailing),
            const SizedBox(height: Space.x4),
          ],
          child,
        ],
      ),
    );

    final card = _CardInteraction(
      onTap: onTap,
      builder: (hovered, focused) {
        final box = AnimatedContainer(
          duration: context.motion(Motion.fast),
          curve: Motion.standard,
          decoration: BoxDecoration(
            color: tone == AppCardTone.surface ? p.surface : p.subtle,
            borderRadius: BorderRadius.circular(Radii.card),
            // The focus ring replaces the hairline at the same place, so focus
            // never shifts content (2px ring drawn as a 1px border + 1px outline).
            border: Border.all(color: focused ? p.focusRing : (hovered ? p.borderStrong : p.border)),
            boxShadow: focused ? [BoxShadow(color: p.focusRing, spreadRadius: Borders.focusRing - 1)] : null,
          ),
          child: content,
        );
        // Marks sit on the border's corners, outside the content.
        return CustomPaint(
          foregroundPainter: CornerMarksPainter(color: p.markNeutral),
          child: box,
        );
      },
    );

    // Tab finishes one card before the next. Without the group, reading order
    // zig-zags between side-by-side cards (attribution row, LESS row, ...).
    final grouped = FocusTraversalGroup(child: card);
    return semanticLabel == null ? grouped : Semantics(container: true, label: semanticLabel, child: grouped);
  }
}

/// Title on the left, trailing widget on the right; the trailing widget
/// drops below the title when the card is too narrow for both.
/// Must stay intrinsic-safe (no LayoutBuilder): see the comment in build.
class _CardHeader extends StatelessWidget {
  const _CardHeader({this.title, this.subtitle, this.subtitleView, this.trailing});

  final String? title;
  final String? subtitle;
  final Widget? subtitleView;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heading = title == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel(title!),
              if (subtitleView != null || subtitle != null) ...[
                const SizedBox(height: Space.x1),
                DefaultTextStyle.merge(
                  style: TypeScale.small.copyWith(color: p.textSecondary),
                  child: subtitleView ?? Text(subtitle!),
                ),
              ],
            ],
          );
    if (heading == null) return Align(alignment: Alignment.centerRight, child: trailing);
    if (trailing == null) return heading;
    // A Wrap rather than a LayoutBuilder: it right-aligns the trailing widget
    // on one line and drops it below the title when space runs out, and,
    // unlike LayoutBuilder, it can report intrinsic sizes, so cards stay safe
    // inside IntrinsicHeight/IntrinsicWidth.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.x4,
      runSpacing: Space.x2,
      children: [heading, trailing!],
    );
  }
}

/// Hover and keyboard focus for a tappable card: Tab focuses, Enter/Space
/// activates, and the builder draws the 2px focus ring like every other
/// control. A plain card passes through untouched.
class _CardInteraction extends StatefulWidget {
  const _CardInteraction({required this.onTap, required this.builder});

  final VoidCallback? onTap;
  final Widget Function(bool hovered, bool focused) builder;

  @override
  State<_CardInteraction> createState() => _CardInteractionState();
}

class _CardInteractionState extends State<_CardInteraction> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    if (onTap == null) return widget.builder(false, false);
    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap())},
      child: Semantics(
        button: true,
        child: GestureDetector(onTap: onTap, child: widget.builder(_hovered, _focused)),
      ),
    );
  }
}

/// 12px uppercase label with +0.04em tracking, used for section and card titles.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text.toUpperCase(),
      style: TypeScale.monoLabel.copyWith(color: color ?? context.palette.textSecondary),
    ),
  );
}

/// Page or section heading, with an optional mono index ("01") above the
/// title, like a numbered figure in a technical document.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.index});

  final String title;
  final int? index;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heading = Text(title, style: TypeScale.h2.copyWith(color: p.textPrimary));
    if (index == null) return Semantics(header: true, child: heading);
    return Semantics(
      header: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(
              index!.toString().padLeft(2, '0'),
              style: TypeScale.monoLabel.copyWith(color: p.textSecondary),
            ),
          ),
          const SizedBox(height: 2),
          heading,
        ],
      ),
    );
  }
}

/// Short L-shaped marks at each corner, like registration marks on a
/// technical drawing.
class CornerMarksPainter extends CustomPainter {
  const CornerMarksPainter({required this.color, this.length = 7});

  final Color color;
  final double length;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final w = size.width - 0.5;
    final h = size.height - 0.5;
    const o = 0.5;
    final path = Path()
      ..moveTo(o, length)
      ..lineTo(o, o)
      ..lineTo(length, o)
      ..moveTo(w - length, o)
      ..lineTo(w, o)
      ..lineTo(w, length)
      ..moveTo(w, h - length)
      ..lineTo(w, h)
      ..lineTo(w - length, h)
      ..moveTo(length, h)
      ..lineTo(o, h)
      ..lineTo(o, h - length);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(CornerMarksPainter old) => old.color != color || old.length != length;
}

/// Page background: the bg colour with a faint dot grid, the "graph paper" a
/// measurement tool sits on.
///
/// Place it BEHIND a scroll view (e.g. in a Stack), never inside one: the
/// grid is sized to the viewport, isolated in a RepaintBoundary and marked
/// complex, so the engine rasterises it once and reuses it on every scroll
/// frame. Painting it inside scrolling content repaints thousands of dots per
/// frame, which is what made the first version lag.
class PageBackdrop extends StatelessWidget {
  const PageBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _DotGridPainter(dot: p.borderStrong, background: p.bg),
        isComplex: true,
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  _DotGridPainter({required this.dot, required this.background});

  final Color dot;
  final Color background;
  static const double _step = 24;

  Size? _cachedSize;
  Float32List? _points;

  /// All dot positions for [size], computed once per size and drawn with a
  /// single drawRawPoints call.
  Float32List _pointsFor(Size size) {
    final cached = _points;
    if (_cachedSize == size && cached != null) return cached;
    final cols = (size.width / _step).floor();
    final rows = (size.height / _step).floor();
    final list = Float32List(cols * rows * 2);
    var i = 0;
    for (var r = 1; r <= rows; r++) {
      for (var c = 1; c <= cols; c++) {
        list[i++] = c * _step + 0.5;
        list[i++] = r * _step + 0.5;
      }
    }
    _cachedSize = size;
    return _points = list;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    canvas.drawRawPoints(
      PointMode.points,
      _pointsFor(size),
      Paint()
        ..color = dot
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.square,
    );
  }

  @override
  bool shouldRepaint(_DotGridPainter old) => old.dot != dot || old.background != background;
}

/// Keyboard key cap for shortcut hints.
class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: Space.x1 + 2),
      decoration: BoxDecoration(
        color: p.subtle,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: p.borderStrong),
      ),
      child: Align(
        widthFactor: 1,
        child: Text(label, style: TypeScale.caption.copyWith(color: p.textSecondary, height: 1)),
      ),
    );
  }
}
