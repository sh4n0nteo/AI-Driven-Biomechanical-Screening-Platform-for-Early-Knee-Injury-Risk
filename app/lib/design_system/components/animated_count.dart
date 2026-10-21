import 'package:flutter/widgets.dart';

import '../theme.dart';
import '../tokens.dart';

/// A displayed number that moves to each new value instead of jumping
/// (D-033). It first shows [value] as is, or counts up from [from] when one
/// is given. Integers count in whole steps. At once under reduced motion.
///
/// Assistive technology reads [format] of the final value, never a number on
/// the way.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({super.key, required this.value, required this.format, this.style, this.from});

  final num value;
  final String Function(num v) format;
  final TextStyle? style;
  final num? from;

  @override
  Widget build(BuildContext context) => Semantics(
    label: format(value),
    excludeSemantics: true,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: from?.toDouble(), end: value.toDouble()),
      duration: context.motion(Motion.long),
      curve: Motion.emphasized,
      builder: (_, v, _) => Text(format(value is int ? v.round() : v), style: style),
    ),
  );
}
