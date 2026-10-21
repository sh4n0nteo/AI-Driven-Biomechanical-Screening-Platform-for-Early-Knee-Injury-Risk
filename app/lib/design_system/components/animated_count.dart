import 'package:flutter/widgets.dart';

import '../theme.dart';
import '../tokens.dart';

/// A displayed number that counts to its value (D-033): up from [from] when it
/// first appears, then from wherever it is to each new value. Integer values
/// count in whole steps. Under reduced motion it shows the value at once.
///
/// The text is excluded from semantics while it moves; [format] of the final
/// value is what assistive technology reads.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({super.key, required this.value, required this.format, this.style, this.from = 0});

  final num value;
  final String Function(num v) format;
  final TextStyle? style;
  final num from;

  @override
  Widget build(BuildContext context) => Semantics(
    label: format(value),
    excludeSemantics: true,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: from.toDouble(), end: value.toDouble()),
      duration: context.motion(Motion.long),
      curve: Motion.emphasized,
      builder: (_, v, _) => Text(format(value is int ? v.round() : v), style: style),
    ),
  );
}
