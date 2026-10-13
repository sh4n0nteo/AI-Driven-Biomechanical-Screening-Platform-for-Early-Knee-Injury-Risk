import 'dart:ui' show PathMetric;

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
            _CardHeader(title: title, subtitle: subtitle, trailing: trailing),
            const SizedBox(height: Space.x4),
          ],
          child,
        ],
      ),
    );

    final decorated = _HoverBorder(
      enabled: onTap != null,
      builder: (hovered) => AnimatedContainer(
        duration: context.motion(Motion.fast),
        curve: Motion.curve,
        decoration: BoxDecoration(
          color: tone == AppCardTone.surface ? p.surface : p.subtle,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: hovered ? p.borderStrong : p.border),
        ),
        child: content,
      ),
    );

    final card = onTap == null
        ? decorated
        : Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(Radii.card), child: decorated),
          );
    return semanticLabel == null ? card : Semantics(container: true, label: semanticLabel, child: card);
  }
}

/// Title on the left, trailing widget on the right; the trailing widget
/// drops below the title when the card is too narrow for both.
/// Must stay intrinsic-safe (no LayoutBuilder): see the comment in build.
class _CardHeader extends StatelessWidget {
  const _CardHeader({this.title, this.subtitle, this.trailing});

  final String? title;
  final String? subtitle;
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
              if (subtitle != null) ...[
                const SizedBox(height: Space.x1),
                Text(subtitle!, style: TypeScale.small.copyWith(color: p.textSecondary)),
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

class _HoverBorder extends StatefulWidget {
  const _HoverBorder({required this.enabled, required this.builder});

  final bool enabled;
  final Widget Function(bool hovered) builder;

  @override
  State<_HoverBorder> createState() => _HoverBorderState();
}

class _HoverBorderState extends State<_HoverBorder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.builder(false);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(_hovered),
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
      style: TypeScale.label.copyWith(color: color ?? context.palette.textSecondary),
    ),
  );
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
