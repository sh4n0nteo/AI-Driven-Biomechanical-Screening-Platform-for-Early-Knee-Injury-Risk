import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../icons.dart';
import '../theme.dart';
import '../tokens.dart';
import 'surfaces.dart';

/// Visual tone of a screening outcome. Kept in the design system (not the
/// domain) so components stay independent of domain types; features map
/// domain verdicts onto these.
enum RiskTone { elevated, typical, insufficient }

/// The colour + icon + label triple for a tone (WCAG 1.4.1: never colour alone).
@immutable
class RiskStyle {
  const RiskStyle({
    required this.fg,
    required this.bg,
    required this.border,
    required this.dashed,
    required this.icon,
    required this.shortLabel,
    required this.longLabel,
  });

  factory RiskStyle.of(BuildContext context, RiskTone tone) {
    final p = context.palette;
    return switch (tone) {
      RiskTone.elevated => RiskStyle(
        fg: p.elevatedFg,
        bg: p.elevatedBg,
        border: p.elevatedBorder,
        dashed: false,
        icon: AppIcons.elevated,
        shortLabel: S.toneElevatedShort,
        longLabel: S.verdictElevated,
      ),
      RiskTone.typical => RiskStyle(
        fg: p.typicalFg,
        bg: p.typicalBg,
        border: p.typicalBorder,
        dashed: false,
        icon: AppIcons.typical,
        shortLabel: S.toneTypicalShort,
        longLabel: S.verdictTypical,
      ),
      RiskTone.insufficient => RiskStyle(
        fg: p.insufficientFg,
        bg: p.insufficientBg,
        border: p.insufficientBorder,
        dashed: true,
        icon: AppIcons.insufficient,
        shortLabel: S.toneInsufficientShort,
        longLabel: S.verdictInsufficient,
      ),
    };
  }

  final Color fg;
  final Color bg;
  final Color border;
  final bool dashed;
  final IconData icon;
  final String shortLabel;
  final String longLabel;
}

enum VerdictBadgeSize { small, medium, large }

/// Risk-state badge: tinted container, state glyph, text label.
///
/// small = table chip (short label), medium = inline (long label),
/// large = verdict card header.
class VerdictBadge extends StatelessWidget {
  const VerdictBadge({super.key, required this.tone, this.size = VerdictBadgeSize.medium, this.label});

  final RiskTone tone;
  final VerdictBadgeSize size;

  /// Overrides the default label for this tone.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final s = RiskStyle.of(context, tone);
    final text = label ?? (size == VerdictBadgeSize.small ? s.shortLabel : s.longLabel);

    final (double h, double iconSize, TextStyle style, EdgeInsets pad, double radius) = switch (size) {
      VerdictBadgeSize.small => (
        22.0,
        14.0,
        TypeScale.smallStrong,
        const EdgeInsets.symmetric(horizontal: Space.x2),
        Radii.control,
      ),
      VerdictBadgeSize.medium => (
        28.0,
        16.0,
        TypeScale.bodyStrong,
        const EdgeInsets.symmetric(horizontal: Space.x3 - 2),
        Radii.control,
      ),
      VerdictBadgeSize.large => (
        48.0,
        22.0,
        TypeScale.title,
        const EdgeInsets.symmetric(horizontal: Space.x4),
        Radii.card,
      ),
    };

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(s.icon, size: iconSize, color: s.fg),
        SizedBox(width: size == VerdictBadgeSize.large ? Space.x3 : Space.x1 + 2),
        Flexible(
          child: Text(
            text,
            style: style.copyWith(color: s.fg),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final box = Container(
      constraints: BoxConstraints(minHeight: h),
      padding: pad,
      decoration: BoxDecoration(
        color: s.bg,
        borderRadius: BorderRadius.circular(radius),
        border: s.dashed ? null : Border.all(color: s.border),
      ),
      child: Align(widthFactor: 1, child: row),
    );

    return Semantics(
      label: text,
      excludeSemantics: true,
      child: s.dashed
          ? CustomPaint(
              foregroundPainter: DashedBorderPainter(color: s.border, radius: radius),
              child: box,
            )
          : box,
    );
  }
}

enum ConfidenceLevel { low, moderate, high }

/// Three-segment confidence meter. Always labelled "Confidence: X" so it is
/// never read as a risk level; the exact calibrated score lives in the tooltip
/// because two decimals of a mock score would be false precision.
class ConfidenceBand extends StatelessWidget {
  const ConfidenceBand({super.key, required this.level, this.scoreTooltip});

  final ConfidenceLevel level;
  final String? scoreTooltip;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = switch (level) {
      ConfidenceLevel.low => S.confidenceLow,
      ConfidenceLevel.moderate => S.confidenceModerate,
      ConfidenceLevel.high => S.confidenceHigh,
    };
    final filled = level.index + 1;
    final meter = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Container(
            width: 14,
            height: 6,
            decoration: BoxDecoration(
              color: i < filled ? p.textPrimary : p.border,
              borderRadius: BorderRadius.circular(Radii.mark),
            ),
          ),
        ],
        const SizedBox(width: Space.x2),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${S.confidence}: ',
                  style: TextStyle(color: p.textSecondary),
                ),
                TextSpan(
                  text: label,
                  style: TextStyle(color: p.textPrimary, fontWeight: TypeScale.medium),
                ),
              ],
            ),
            style: TypeScale.small,
          ),
        ),
        if (scoreTooltip != null) ...[
          const SizedBox(width: Space.x1),
          Icon(AppIcons.info, size: 14, color: p.textSecondary),
        ],
      ],
    );
    final semantic = Semantics(label: S.confidenceLabel(label), excludeSemantics: true, child: meter);
    return scoreTooltip == null ? semantic : Tooltip(message: scoreTooltip, child: semantic);
  }
}
