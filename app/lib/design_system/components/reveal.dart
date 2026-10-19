import 'package:flutter/widgets.dart';

import '../theme.dart';
import '../tokens.dart';

/// One-shot entrance choreography for a screen (D-031).
///
/// A [Reveal] owns one controller that runs once over [total]. Each part of
/// the screen animates over its own slice of that timeline ([RevealIn], or
/// [Reveal.slice] for custom drawing), so a staggered list of 20 rows still
/// costs a single ticker, and the order of the reveal is written down in one
/// place: the start times passed by the callers.
///
/// Without an enclosing enabled [Reveal], or under reduced motion, every part
/// renders at rest (t = 1) on the first frame.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  /// The whole choreography. Slices are clamped into it.
  static final Duration total = Motion.slow * 2;

  /// The reveal's clock, or null when there is nothing to animate.
  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RevealScope>()?.animation;

  /// Progress 0..1 of the slice [start, start + length] at timeline value [v],
  /// shaped by [curve].
  static double slice(double v, Duration start, Duration length, [Curve curve = Motion.standard]) =>
      _interval(start, length, curve).transform(v);

  static Interval _interval(Duration start, Duration length, Curve curve) {
    final t = total.inMicroseconds;
    final b = (start.inMicroseconds / t).clamp(0.0, 1.0);
    final e = ((start + length).inMicroseconds / t).clamp(b, 1.0);
    return Interval(b, e, curve: curve);
  }

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Reveal.total);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.enabled && !context.reduceMotion) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _RevealScope(animation: _c, child: widget.child);
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_RevealScope old) => old.animation != animation;
}

/// Fades its child in and lifts it [Space.x2] into place over the slice
/// starting at [start]. Transform and opacity only, so it never moves layout:
/// the child's space is reserved from the first frame.
class RevealIn extends StatelessWidget {
  const RevealIn({super.key, required this.start, this.length = Motion.base, required this.child});

  /// Position in the list times [Motion.stagger], plus any offset.
  final Duration start;
  final Duration length;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clock = Reveal.maybeOf(context);
    if (clock == null) return child;
    final t = clock.drive(CurveTween(curve: Reveal._interval(start, length, Motion.standard)));
    return FadeTransition(
      opacity: t,
      child: AnimatedBuilder(
        animation: t,
        builder: (_, child) => Transform.translate(offset: Offset(0, (1 - t.value) * Space.x2), child: child),
        child: child,
      ),
    );
  }
}

/// Fades and lifts its child in once, when it first appears (a validation
/// message, an empty state). Same motion as [RevealIn] without a screen
/// clock; at rest under reduced motion.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: context.motion(Motion.base),
    curve: Motion.standard,
    builder: (_, t, child) => Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, (1 - t) * Space.x2), child: child),
    ),
    child: child,
  );
}
