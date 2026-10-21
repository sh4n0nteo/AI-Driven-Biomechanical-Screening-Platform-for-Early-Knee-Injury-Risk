import 'dart:math' as math;

import 'package:flutter/services.dart';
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
/// renders at rest (t = 1) on the first frame. Any pointer down or key press
/// while it runs jumps it to rest (D-033): an examiner who has seen it once
/// shouldn't have to wait through it again.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.enabled, this.total = resultsTotal, required this.child});

  final bool enabled;

  /// The whole choreography. A slice that would run past it is a bug in the
  /// caller's timing, not something to clip silently.
  final Duration total;
  final Widget child;

  /// The results reveal (D-033 cap). [slice] and [drive] are on this timeline.
  static const Duration resultsTotal = Motion.revealCap;

  /// Page entrances (D-033 addendum): a page's blocks enter [Motion.stagger]
  /// apart, starting once the route's fade-through has handed over
  /// ([pageDelay]). Only [pageSlots] steps exist: every block from the sixth
  /// on enters with the sixth, so nothing shows before the blocks above it.
  /// Short because pages are revisited: 0.4 x base + 5 staggers + base = 0.7 s.
  static const int pageSlots = 6;
  static final Duration pageDelay = Motion.base * Motion.handover;
  static final Duration pageTotal = pageDelay + Motion.stagger * (pageSlots - 1) + Motion.base;

  /// The reveal's clock, or null when there is nothing to animate.
  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RevealScope>()?.animation;

  /// The enclosing reveal's [total] (the results timeline when there is none).
  static Duration totalOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RevealScope>()?.total ?? resultsTotal;

  /// Progress 0..1 of the slice [start, start + length] at timeline value [v]
  /// of the results reveal, shaped by [curve].
  static double slice(double v, Duration start, Duration length, [Curve curve = Motion.standard]) =>
      _interval(start, length, curve, resultsTotal).transform(v);

  /// The slice [start, start + length] of the results reveal's [clock] as its
  /// own 0..1 animation, for painters and counters that read a value rather
  /// than rebuild.
  static Animation<double> drive(
    Animation<double> clock,
    Duration start,
    Duration length, [
    Curve curve = Motion.standard,
  ]) => clock.drive(CurveTween(curve: _interval(start, length, curve, resultsTotal)));

  static Interval _interval(Duration start, Duration length, Curve curve, Duration total) {
    assert(start + length <= total, 'reveal slice ends at ${start + length}, after the $total cap');
    final t = total.inMicroseconds;
    final b = (start.inMicroseconds / t).clamp(0.0, 1.0);
    final e = ((start + length).inMicroseconds / t).clamp(b, 1.0);
    return Interval(b, e, curve: curve);
  }

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.total);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.enabled && !context.reduceMotion) {
      HardwareKeyboard.instance.addHandler(_onKey);
      _c.forward().whenCompleteOrCancel(() => HardwareKeyboard.instance.removeHandler(_onKey));
    } else {
      _c.value = 1;
    }
  }

  void _skip() {
    if (_c.isAnimating) _c.value = 1;
  }

  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent) _skip();
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _skip(),
    child: _RevealScope(animation: _c, total: widget.total, child: widget.child),
  );
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required this.animation, required this.total, required super.child});

  final Animation<double> animation;
  final Duration total;

  @override
  bool updateShouldNotify(_RevealScope old) => old.animation != animation || old.total != total;
}

/// Fades its child in, lifts it [lift] into place and settles its scale from
/// 0.985 to 1 over the slice starting at [start] (D-033). Transform and
/// opacity only, so it never moves layout: the child's space is reserved
/// from the first frame.
class RevealIn extends StatelessWidget {
  const RevealIn({
    super.key,
    required Duration this.start,
    this.length = Motion.base,
    this.lift = Motion.lift,
    required this.child,
  }) : slot = null;

  /// A page block in entrance slot [slot] (0-based, D-033 addendum): it rises
  /// [Space.x3] from [Reveal.pageDelay] + [slot] staggers. Slots from
  /// [Reveal.pageSlots] - 1 on share that last step's timing.
  const RevealIn.slot(int this.slot, {super.key, required this.child})
    : start = null,
      length = Motion.base,
      lift = Space.x3;

  /// Position in the list times [Motion.stagger], plus any offset.
  final Duration? start;
  final int? slot;
  final Duration length;

  /// Entrance travel; rows in a long cascade use a shorter one.
  final double lift;
  final Widget child;

  static const double _fromScale = 0.985;

  @override
  Widget build(BuildContext context) {
    final clock = Reveal.maybeOf(context);
    final slot = this.slot;
    if (clock == null) return child;
    final from = slot == null
        ? start!
        : Reveal.pageDelay + Motion.stagger * math.min(slot, Reveal.pageSlots - 1);
    final t = clock.drive(
      CurveTween(curve: Reveal._interval(from, length, Motion.standard, Reveal.totalOf(context))),
    );
    return FadeTransition(
      opacity: t,
      child: AnimatedBuilder(
        animation: t,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, (1 - t.value) * lift),
          child: Transform.scale(scale: _fromScale + (1 - _fromScale) * t.value, child: child),
        ),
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
