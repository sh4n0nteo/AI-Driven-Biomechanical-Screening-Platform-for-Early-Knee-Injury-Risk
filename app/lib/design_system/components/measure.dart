import 'package:flutter/material.dart';

import '../theme.dart';
import '../tokens.dart';
import 'animated_count.dart';
import 'surfaces.dart';

/// A number with its unit, unit in a lighter weight and secondary colour:
/// "24.3°". Tabular figures come from the type scale.
class MeasureText extends StatelessWidget {
  const MeasureText({super.key, required this.value, this.unit, this.style, this.semanticsLabel});

  final String value;
  final String? unit;
  final TextStyle? style;

  /// Spoken form, e.g. "24.3 degrees". Defaults to value + unit.
  final String? semanticsLabel;

  /// Units glued to the number (no space): degrees, percent.
  static bool _attached(String unit) => unit.startsWith('°') || unit == '%';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = (style ?? TypeScale.bodyStrong.copyWith(color: p.textPrimary)).tabular;
    final u = unit;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: value),
          if (u != null && u.isNotEmpty)
            TextSpan(
              text: _attached(u) ? u : ' $u',
              style: TextStyle(color: p.textSecondary, fontWeight: TypeScale.regular),
            ),
        ],
      ),
      style: base,
      semanticsLabel: semanticsLabel ?? (u == null ? value : '$value $u'),
    );
  }
}

enum StatSize { medium, large }

/// Labelled metric: uppercase label, value + unit, optional caption.
class Stat extends StatelessWidget {
  const Stat({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.caption,
    this.size = StatSize.medium,
    this.trailing,
    this.count,
  });

  final String label;
  final String value;

  /// A count that changes while on screen (D-033): shown with [AnimatedCount]
  /// in place of [value].
  final int? count;
  final String? unit;
  final String? caption;
  final StatSize size;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final valueStyle = (size == StatSize.large ? TypeScale.h1 : TypeScale.h2).copyWith(color: p.textPrimary);
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SectionLabel(label),
          const SizedBox(height: Space.x1 + 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              if (count case final n?)
                AnimatedCount(value: n, format: (v) => '$v', style: valueStyle.tabular)
              else
                Flexible(
                  child: MeasureText(value: value, unit: unit, style: valueStyle),
                ),
              if (trailing != null) ...[const SizedBox(width: Space.x2), trailing!],
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: Space.x1),
            Text(caption!, style: TypeScale.caption.copyWith(color: p.textSecondary)),
          ],
        ],
      ),
    );
  }
}
