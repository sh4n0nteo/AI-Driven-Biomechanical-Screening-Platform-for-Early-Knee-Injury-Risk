import 'package:flutter/material.dart';

import '../theme.dart';
import '../tokens.dart';

enum AppButtonVariant { primary, secondary, ghost }

enum AppButtonSize { medium, small }

/// The one button. Built on [TextButton] so focus, keyboard activation and
/// semantics come from the framework; only the visuals are ours.
///
/// Focus shows a 2px accent ring (keyboard focus only, via Material's focus
/// highlight mode), hover shifts the fill one step, there is no ripple.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.secondary,
    this.size = AppButtonSize.medium,
    this.leadingIcon,
    this.trailingIcon,
    this.expand = false,
    this.tooltip,
    this.statesController,
  });

  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.medium,
    this.leadingIcon,
    this.trailingIcon,
    this.expand = false,
    this.tooltip,
    this.statesController,
  }) : variant = AppButtonVariant.primary;

  const AppButton.ghost({
    super.key,
    required this.label,
    required this.onPressed,
    this.size = AppButtonSize.medium,
    this.leadingIcon,
    this.trailingIcon,
    this.expand = false,
    this.tooltip,
    this.statesController,
  }) : variant = AppButtonVariant.ghost;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final bool expand;
  final String? tooltip;

  /// Lets the design-system gallery pin a state (hover, focus) for review.
  final WidgetStatesController? statesController;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final small = size == AppButtonSize.small;
    final height = small ? Layout.controlHeightSmall : Layout.controlHeight;
    final hPad = small ? Space.x3 - 2 : Space.x4 - 2;
    final iconSize = small ? 14.0 : 16.0;

    final (Color fg, Color bg, Color bgHover, Color border) = switch (variant) {
      AppButtonVariant.primary => (
        p.onAccent,
        p.accent,
        Color.alphaBlend(p.ink.withValues(alpha: 0.12), p.accent),
        p.accent,
      ),
      AppButtonVariant.secondary => (p.textPrimary, p.surface, p.subtle, p.border),
      AppButtonVariant.ghost => (p.textSecondary, Colors.transparent, p.subtle, Colors.transparent),
    };

    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, height)),
      maximumSize: WidgetStatePropertyAll(Size(double.infinity, height)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: hPad)),
      textStyle: WidgetStatePropertyAll(small ? TypeScale.smallStrong : TypeScale.bodyStrong),
      iconSize: WidgetStatePropertyAll(iconSize),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Radii.control))),
      ),
      animationDuration: context.motion(Motion.fast),
      splashFactory: NoSplash.splashFactory,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(0),
      foregroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return p.textTertiary;
        if (variant == AppButtonVariant.ghost && s.contains(WidgetState.hovered)) return p.textPrimary;
        return fg;
      }),
      iconColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return p.textTertiary;
        if (variant == AppButtonVariant.ghost && s.contains(WidgetState.hovered)) return p.textPrimary;
        return fg;
      }),
      backgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) {
          return variant == AppButtonVariant.ghost ? Colors.transparent : p.subtle;
        }
        if (s.contains(WidgetState.hovered) || s.contains(WidgetState.pressed)) return bgHover;
        return bg;
      }),
      side: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.focused)) {
          return BorderSide(
            color: p.accent,
            width: Borders.focusRing,
            strokeAlign: BorderSide.strokeAlignOutside,
          );
        }
        if (s.contains(WidgetState.disabled)) {
          return BorderSide(color: variant == AppButtonVariant.ghost ? Colors.transparent : p.border);
        }
        return BorderSide(color: border);
      }),
      mouseCursor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? SystemMouseCursors.basic : SystemMouseCursors.click,
      ),
    );

    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leadingIcon != null) ...[Icon(leadingIcon), const SizedBox(width: Space.x2)],
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1)),
        if (trailingIcon != null) ...[const SizedBox(width: Space.x2 - 2), Icon(trailingIcon)],
      ],
    );

    Widget button = TextButton(
      onPressed: onPressed,
      style: style,
      statesController: statesController,
      child: child,
    );
    if (expand) button = SizedBox(width: double.infinity, child: button);
    if (tooltip != null) button = Tooltip(message: tooltip, child: button);
    return button;
  }
}

/// Square icon-only button. Always carries a tooltip, which doubles as its
/// accessible label.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.size = AppButtonSize.medium,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dim = size == AppButtonSize.small ? Layout.controlHeightSmall : Layout.controlHeight;
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon),
        iconSize: size == AppButtonSize.small ? 16 : 18,
        constraints: BoxConstraints.tightFor(width: dim, height: dim),
        padding: EdgeInsets.zero,
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Radii.control))),
          ),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          backgroundColor: WidgetStateProperty.resolveWith((s) {
            if (selected) return p.accentSubtle;
            if (s.contains(WidgetState.hovered)) return p.subtle;
            return Colors.transparent;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((s) {
            if (s.contains(WidgetState.disabled)) return p.textTertiary;
            if (selected) return p.accentText;
            if (s.contains(WidgetState.hovered)) return p.textPrimary;
            return p.textSecondary;
          }),
          side: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.focused)
                ? BorderSide(color: p.focusRing, width: Borders.focusRing)
                : BorderSide.none,
          ),
        ),
      ),
    );
  }
}
