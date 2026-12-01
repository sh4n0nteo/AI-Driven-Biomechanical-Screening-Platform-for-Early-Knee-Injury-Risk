import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../icons.dart';
import '../theme.dart';
import '../tokens.dart';
import 'reveal.dart';
import 'surfaces.dart';

enum CalloutTone { neutral, info, systemError }

/// Inline message block. `systemError` is for app faults only (decode
/// failure, unsupported browser) and never for screening outcomes.
class Callout extends StatelessWidget {
  const Callout({
    super.key,
    required this.body,
    this.title,
    this.tone = CalloutTone.neutral,
    this.icon,
    this.actions = const [],
  });

  final String? title;
  final String body;
  final CalloutTone tone;
  final IconData? icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Neutral fill for every tone; the tone shows as a solid 2px rule and the
    // icon colour, not as a translucent tinted box.
    final (Color bar, Color iconColor, IconData defaultIcon) = switch (tone) {
      CalloutTone.neutral => (p.borderStrong, p.textSecondary, AppIcons.info),
      CalloutTone.info => (p.accentText, p.accentText, AppIcons.info),
      CalloutTone.systemError => (p.errorFg, p.errorFg, AppIcons.systemError),
    };
    return Semantics(
      container: true,
      explicitChildNodes: actions.isNotEmpty,
      child: CustomPaint(
        foregroundPainter: AccentBarPainter(color: bar),
        child: Container(
          padding: const EdgeInsets.fromLTRB(Space.x4, Space.x3 + 2, Space.x3 + 2, Space.x3 + 2),
          decoration: BoxDecoration(color: p.subtle, borderRadius: BorderRadius.circular(Radii.card)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon ?? defaultIcon, size: 16, color: iconColor),
              ),
              const SizedBox(width: Space.x3 - 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null) ...[
                      Text(title!, style: TypeScale.smallStrong.copyWith(color: p.textPrimary)),
                      const SizedBox(height: 2),
                    ],
                    Text(body, style: TypeScale.small.copyWith(color: p.textSecondary)),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: Space.x3),
                      Wrap(spacing: Space.x2, runSpacing: Space.x2, children: actions),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Screening-only disclaimer (requirement FR12). Required on every result
/// screen; widget tests look for it by key.
class Disclaimer extends StatelessWidget {
  const Disclaimer({super.key});

  static const testKey = ValueKey('fr12-disclaimer');

  @override
  Widget build(BuildContext context) =>
      const Callout(key: testKey, title: S.disclaimerTitle, body: S.disclaimerBody, icon: AppIcons.info);
}

/// Full-width quiet banner (e.g. "Nothing is saved").
class InlineBanner extends StatelessWidget {
  const InlineBanner({super.key, required this.text, this.icon = AppIcons.lock, this.trailing});

  final String text;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.x4, vertical: Space.x2 + 2),
      decoration: BoxDecoration(
        color: p.subtle,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: p.textSecondary),
          const SizedBox(width: Space.x2 + 2),
          Expanded(
            child: Text(text, style: TypeScale.small.copyWith(color: p.textSecondary)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Designed empty state: icon tile, title, one line of guidance, action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.dashed = true,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Fades and rises in, so arriving at an empty screen reads as a state,
    // not a page that failed to render.
    final content = Appear(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.x6, vertical: Space.x10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: p.border),
              ),
              child: Icon(icon, size: 20, color: p.textSecondary),
            ),
            const SizedBox(height: Space.x4),
            Text(
              title,
              style: TypeScale.title.copyWith(color: p.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Space.x1),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Text(
                body,
                style: TypeScale.body.copyWith(color: p.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
            if (action != null) ...[const SizedBox(height: Space.x5), action!],
          ],
        ),
      ),
    );
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(Radii.card)),
      child: dashed
          ? CustomPaint(
              foregroundPainter: DashedBorderPainter(
                color: p.borderStrong,
                radius: Radii.card,
                dash: 5,
                gap: 4,
              ),
              child: content,
            )
          : content,
    );
  }
}

/// Skeleton placeholder for content areas (no spinners on content). Pulses
/// gently; static when reduced motion is requested.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height, this.radius = Radii.control});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: p.subtle, borderRadius: BorderRadius.circular(radius)),
      ),
    );
  }
}

/// Segmented control: mutually exclusive options, selection uses the accent.
///
/// The selected fill is one pill that slides to the chosen segment (D-033).
/// Segments keep their natural widths, so the pill is painted at each
/// segment's measured place: paint only, never a relayout.
class SegmentedControl<T> extends StatefulWidget {
  const SegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.labelOf,
    this.iconOf,
  });

  final List<T> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final String Function(T)? labelOf;
  final IconData? Function(T)? iconOf;

  @override
  State<SegmentedControl<T>> createState() => _SegmentedControlState<T>();
}

class _SegmentedControlState<T> extends State<SegmentedControl<T>> {
  final _row = GlobalKey();
  late List<GlobalKey> _keys = [for (final _ in widget.options) GlobalKey()];

  /// Each segment's place in the row, once laid out.
  List<Rect>? _rects;

  @override
  void didUpdateWidget(SegmentedControl<T> old) {
    super.didUpdateWidget(old);
    if (old.options.length != widget.options.length) {
      _keys = [for (final _ in widget.options) GlobalKey()];
      _rects = null;
    }
  }

  void _measure(Duration _) {
    if (!mounted) return;
    final row = _row.currentContext?.findRenderObject() as RenderBox?;
    if (row == null || !row.hasSize) return;
    final rects = <Rect>[];
    for (final k in _keys) {
      final box = k.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      rects.add(box.localToGlobal(Offset.zero, ancestor: row) & box.size);
    }
    final old = _rects;
    if (old == null ||
        old.length != rects.length ||
        [for (var i = 0; i < rects.length; i++) old[i] != rects[i]].any((c) => c)) {
      setState(() => _rects = rects);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    WidgetsBinding.instance.addPostFrameCallback(_measure);
    final at = widget.options.indexOf(widget.selected);
    final rects = _rects;
    final target = rects == null || at < 0 ? null : rects[at];
    return Container(
      height: Layout.controlHeight,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.subtle,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: p.border),
      ),
      child: Stack(
        children: [
          if (target != null)
            Positioned.fill(
              child: TweenAnimationBuilder<Rect?>(
                tween: RectTween(end: target),
                duration: context.motion(Motion.base),
                curve: Motion.standard,
                builder: (_, r, _) => CustomPaint(
                  painter: _PillPainter(rect: r!, fill: p.surface, border: p.border),
                ),
              ),
            ),
          Row(
            key: _row,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, o) in widget.options.indexed)
                Flexible(
                  child: _Segment(
                    key: _keys[i],
                    label: widget.labelOf?.call(o) ?? '$o',
                    icon: widget.iconOf?.call(o),
                    selected: o == widget.selected,
                    // Until the pill has a place to go, the segment fills itself.
                    fill: o == widget.selected && target == null,
                    onTap: () => widget.onChanged(o),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PillPainter extends CustomPainter {
  _PillPainter({required this.rect, required this.fill, required this.border});

  final Rect rect;
  final Color fill;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(rect.deflate(0.5), const Radius.circular(Radii.control));
    canvas
      ..drawRRect(r, Paint()..color = fill)
      ..drawRRect(
        r,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke,
      );
  }

  @override
  bool shouldRepaint(_PillPainter old) => old.rect != rect || old.fill != fill || old.border != border;
}

class _Segment extends StatefulWidget {
  const _Segment({
    super.key,
    required this.label,
    required this.selected,
    required this.fill,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool fill;
  final VoidCallback onTap;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = widget.selected ? p.textPrimary : (_hovered ? p.textPrimary : p.textSecondary);
    return Semantics(
      button: true,
      selected: widget.selected,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: context.motion(Motion.fast),
            curve: Motion.standard,
            padding: const EdgeInsets.symmetric(horizontal: Space.x3),
            // The selected fill is the control's sliding pill; a segment draws
            // its own only before the pill has been placed.
            decoration: BoxDecoration(
              color: widget.fill ? p.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(
                color: _focused ? p.focusRing : (widget.fill ? p.border : Colors.transparent),
                width: _focused ? Borders.focusRing : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 14, color: fg),
                  const SizedBox(width: Space.x1 + 2),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TypeScale.smallStrong.copyWith(color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small shortcut hint row: "Keyboard  ← → I K Space".
class ShortcutHint extends StatelessWidget {
  const ShortcutHint({super.key, required this.keys, this.label});

  final List<String> keys;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: Space.x1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (label != null) ...[
          Icon(AppIcons.keyboard, size: 14, color: p.textSecondary),
          Padding(
            padding: const EdgeInsets.only(right: Space.x1),
            child: Text(label!, style: TypeScale.caption.copyWith(color: p.textSecondary)),
          ),
        ],
        for (final k in keys) KeyCap(k),
      ],
    );
  }
}
