import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../icons.dart';
import '../theme.dart';
import '../tokens.dart';

/// Neutral information chip (e.g. capture configuration, "Estimated").
/// Optionally selectable, in which case selection uses the accent.
class AppChip extends StatefulWidget {
  const AppChip({
    super.key,
    required this.label,
    this.icon,
    this.tooltip,
    this.onTap,
    this.selected = false,
    this.dense = false,
  });

  final String label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onTap;
  final bool selected;
  final bool dense;

  @override
  State<AppChip> createState() => _AppChipState();
}

class _AppChipState extends State<AppChip> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final interactive = widget.onTap != null;
    final fg = widget.selected ? p.accentText : p.textSecondary;
    final bg = widget.selected ? p.accentSubtle : (_hovered && interactive ? p.subtle : p.surface);
    final border = _focused ? p.focusRing : (widget.selected ? p.accent.withValues(alpha: 0.5) : p.border);

    Widget chip = AnimatedContainer(
      duration: context.motion(Motion.fast),
      curve: Motion.curve,
      height: widget.dense ? 20 : 24,
      padding: EdgeInsets.symmetric(horizontal: widget.dense ? Space.x1 + 2 : Space.x2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: border, width: _focused ? Borders.focusRing : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: widget.dense ? 12 : 14, color: fg),
            const SizedBox(width: Space.x1 + 2),
          ],
          Flexible(
            child: Text(
              widget.label,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: (widget.dense ? TypeScale.caption : TypeScale.smallStrong).copyWith(
                color: fg,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );

    if (interactive) {
      chip = FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap!())},
        child: GestureDetector(onTap: widget.onTap, child: chip),
      );
      chip = Semantics(button: true, selected: widget.selected, child: chip);
    }
    if (widget.tooltip != null) chip = Tooltip(message: widget.tooltip, child: chip);
    return chip;
  }
}

/// Persistent top-bar pill shown whenever the mock pipeline is active, so
/// mock output can never be mistaken for model output. High-contrast neutral,
/// deliberately not a semantic or brand colour.
class DemoDataPill extends StatelessWidget {
  const DemoDataPill({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: S.demoDataTooltip,
      child: Semantics(
        label: '${S.demoData}. ${S.demoDataTooltip}',
        excludeSemantics: true,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: Space.x2 + 2),
          decoration: BoxDecoration(color: p.inverseBg, borderRadius: BorderRadius.circular(Radii.pill)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.demo, size: 13, color: p.inverseText),
              const SizedBox(width: Space.x1 + 2),
              Text(S.demoData, style: TypeScale.smallStrong.copyWith(color: p.inverseText, height: 1)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Quiet trust signal: processing happens in this tab.
class OnDeviceBadge extends StatelessWidget {
  const OnDeviceBadge({super.key, this.label = S.onDevice});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: S.onDeviceTooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.onDevice, size: 15, color: p.textSecondary),
          const SizedBox(width: Space.x1 + 2),
          Text(label, style: TypeScale.small.copyWith(color: p.textSecondary)),
        ],
      ),
    );
  }
}
