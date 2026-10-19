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
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({super.key, this.width, required this.height, this.radius = Radii.control});

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    // One breath = two slow steps (out and back).
    duration: Motion.slow * 2,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(p.subtle, p.border, Motion.standard.transform(_c.value)),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

/// Segmented control: mutually exclusive options, selection uses the accent.
class SegmentedControl<T> extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: Layout.controlHeight,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.subtle,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final o in options)
            Flexible(
              child: _Segment(
                label: labelOf?.call(o) ?? '$o',
                icon: iconOf?.call(o),
                selected: o == selected,
                onTap: () => onChanged(o),
              ),
            ),
        ],
      ),
    );
  }
}

class _Segment extends StatefulWidget {
  const _Segment({required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final IconData? icon;
  final bool selected;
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
            decoration: BoxDecoration(
              color: widget.selected ? p.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(
                color: _focused ? p.focusRing : (widget.selected ? p.border : Colors.transparent),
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
