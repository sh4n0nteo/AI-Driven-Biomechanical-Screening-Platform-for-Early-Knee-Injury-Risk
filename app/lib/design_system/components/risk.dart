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
///
/// Only [RiskTone.elevated] carries a hue. "Not flagged" and "unable to
/// assess" are neutral and differ by glyph shape (check vs dashed circle) and
/// by the dashed outline, the way a lab report leaves normal values unmarked.
@immutable
class RiskStyle {
  const RiskStyle({
    required this.mark,
    required this.solidFill,
    required this.onSolid,
    required this.dashed,
    required this.icon,
    required this.shortLabel,
    required this.longLabel,
  });

  factory RiskStyle.of(BuildContext context, RiskTone tone) {
    final p = context.palette;
    return switch (tone) {
      RiskTone.elevated => RiskStyle(
        mark: p.elevated,
        solidFill: p.elevatedSolid,
        onSolid: p.onElevatedSolid,
        dashed: false,
        icon: AppIcons.elevated,
        shortLabel: S.toneElevatedShort,
        longLabel: S.verdictElevated,
      ),
      RiskTone.typical => RiskStyle(
        mark: p.textPrimary,
        solidFill: p.subtle,
        onSolid: p.textPrimary,
        dashed: false,
        icon: AppIcons.typical,
        shortLabel: S.toneTypicalShort,
        longLabel: S.verdictTypical,
      ),
      RiskTone.insufficient => RiskStyle(
        mark: p.textSecondary,
        solidFill: p.bg,
        onSolid: p.textSecondary,
        dashed: true,
        icon: AppIcons.insufficient,
        shortLabel: S.toneInsufficientShort,
        longLabel: S.verdictInsufficient,
      ),
    };
  }

  /// Glyph colour on a neutral background.
  final Color mark;

  /// Fill of the large verdict block.
  final Color solidFill;

  /// Text and glyph colour on [solidFill].
  final Color onSolid;
  final bool dashed;
  final IconData icon;
  final String shortLabel;
  final String longLabel;
}

enum VerdictBadgeSize { small, medium, large }

/// Risk-state badge. No translucent tints anywhere:
///
/// - small / medium: neutral outlined container, the state glyph in its
///   colour, the label in primary text (a status marker, as in table rows).
/// - large: the verdict block. Elevated is a solid fill with white text;
///   not flagged is a quiet neutral fill; unable to assess is a dashed outline.
class VerdictBadge extends StatelessWidget {
  const VerdictBadge({super.key, required this.tone, this.size = VerdictBadgeSize.medium, this.label});

  final RiskTone tone;
  final VerdictBadgeSize size;

  /// Overrides the default label for this tone.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = RiskStyle.of(context, tone);
    final large = size == VerdictBadgeSize.large;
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
        20.0,
        TypeScale.title,
        const EdgeInsets.symmetric(horizontal: Space.x4),
        Radii.card,
      ),
    };

    final glyph = large ? s.onSolid : s.mark;
    final textColor = large ? s.onSolid : (tone == RiskTone.insufficient ? p.textSecondary : p.textPrimary);
    final fill = large ? s.solidFill : Colors.transparent;
    final outline = s.dashed ? null : (large ? null : Border.all(color: p.border));

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(s.icon, size: iconSize, color: glyph),
        SizedBox(width: large ? Space.x3 : Space.x1 + 2),
        Flexible(
          child: Text(
            text,
            style: style.copyWith(color: textColor),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final box = Container(
      constraints: BoxConstraints(minHeight: h),
      padding: pad,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(radius), border: outline),
      child: Align(widthFactor: 1, child: row),
    );

    return Semantics(
      label: text,
      excludeSemantics: true,
      child: s.dashed
          ? CustomPaint(
              foregroundPainter: DashedBorderPainter(color: p.markNeutral, radius: radius),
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
class ConfidenceMeter extends StatelessWidget {
  const ConfidenceMeter({super.key, required this.level, this.scoreTooltip});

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
