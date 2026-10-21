import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme.dart';
import '../tokens.dart';

enum AppButtonVariant { primary, secondary, ghost }

enum AppButtonSize { medium, small }

/// The one button. Built on [TextButton] so focus, keyboard activation and
/// semantics come from the framework; only the visuals are ours.
///
/// Focus shows a 2px ring offset 2px outside the button (keyboard focus only,
/// via Material's focus highlight mode). The offset keeps the ring visible on
/// any fill, including a primary button the same colour as the ring. Hover
/// shifts the fill one step; there is no ripple.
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
        // Mixing in the mid-grey moves the fill toward the middle in both
        // themes: lighter for an ink button, darker for a near-white one.
        Color.alphaBlend(p.textSecondary.withValues(alpha: 0.22), p.accent),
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

    Widget button = _FocusRing(
      controller: statesController,
      builder: (controller) =>
          TextButton(onPressed: onPressed, style: style, statesController: controller, child: child),
    );
    if (onPressed != null) button = _PressScale(child: button);
    if (expand) button = SizedBox(width: double.infinity, child: button);
    if (tooltip != null) button = Tooltip(message: tooltip, child: button);
    return button;
  }
}

/// Draws the keyboard focus ring outside its child without affecting layout
/// (like CSS `outline-offset`), driven by the button's own widget states.
class _FocusRing extends StatefulWidget {
  const _FocusRing({required this.builder, this.controller});

  final WidgetStatesController? controller;
  final Widget Function(WidgetStatesController controller) builder;

  @override
  State<_FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<_FocusRing> {
  WidgetStatesController? _own;

  WidgetStatesController get _controller => widget.controller ?? (_own ??= WidgetStatesController());

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(_FocusRing old) {
    super.didUpdateWidget(old);
    final previous = old.controller ?? _own;
    if (previous != _controller) {
      previous?.removeListener(_changed);
      _controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  bool _focused = false;

  // The button updates its controller during its own build (e.g. marking
  // itself disabled), so only react to focus changes, and defer the rebuild
  // to after the frame if one arrives mid-build.
  void _changed() {
    final focused = _controller.value.contains(WidgetState.focused);
    if (focused == _focused) return;
    void apply() {
      if (mounted) setState(() => _focused = _controller.value.contains(WidgetState.focused));
    }

    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  Widget build(BuildContext context) {
    const offset = Borders.focusRing * 2;
    final focused = _focused;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.builder(_controller),
        if (focused)
          Positioned(
            left: -offset,
            top: -offset,
            right: -offset,
            bottom: -offset,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.control + offset),
                  border: Border.all(color: context.palette.focusRing, width: Borders.focusRing),
                ),
              ),
            ),
          ),
      ],
    );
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
      child: _PressScale(
        enabled: onPressed != null,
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
              if (selected) return p.subtle;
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
      ),
    );
  }
}

/// Press feedback: the control sinks slightly while a pointer is down.
/// Transform only, so it never moves layout; off under reduced motion.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  /// Small enough to read as "pressed", not as a zoom (D-033).
  static const double pressed = 0.98;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? _PressScale.pressed : 1,
        duration: context.motion(Motion.fast),
        curve: Motion.standard,
        child: widget.child,
      ),
    );
  }
}
