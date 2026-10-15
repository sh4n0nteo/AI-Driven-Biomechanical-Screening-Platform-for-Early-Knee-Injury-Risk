import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../icons.dart';
import '../theme.dart';
import '../tokens.dart';
import 'surfaces.dart';

/// Visual tone of a screening outcome. Kept in the design system (not the
/// domain) so components stay independent of domain types; features map
/// domain score states onto these (D-018): above the cut-off = elevated,
/// below = typical.
enum RiskTone { elevated, typical, inconclusive, checklistOnly, insufficient }

/// The colour + icon + label triple for a tone (WCAG 1.4.1: never colour alone).
///
/// Only [RiskTone.elevated] carries a hue. The four neutral tones differ by
/// glyph shape and by how the large block is drawn, so each survives
/// greyscale:
///
/// - typical: solid neutral fill, no outline, check glyph;
/// - inconclusive: no fill, heavy 2 px solid outline, two-way arrow glyph;
/// - checklist only: no fill, hairline outline, list glyph, secondary text;
/// - insufficient: no fill, dashed outline, dashed-circle glyph.
@immutable
class RiskStyle {
  const RiskStyle({
    required this.mark,
    required this.solidFill,
    required this.onSolid,
    required this.dashed,
    required this.outlineWidth,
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
        outlineWidth: 0,
        icon: AppIcons.elevated,
        shortLabel: S.toneAboveShort,
        longLabel: S.stateAbove,
      ),
      RiskTone.typical => RiskStyle(
        mark: p.textPrimary,
        solidFill: p.subtle,
        onSolid: p.textPrimary,
        dashed: false,
        outlineWidth: 0,
        icon: AppIcons.typical,
        shortLabel: S.toneBelowShort,
        longLabel: S.stateBelow,
      ),
      RiskTone.inconclusive => RiskStyle(
        mark: p.textPrimary,
        solidFill: p.bg,
        onSolid: p.textPrimary,
        dashed: false,
        outlineWidth: 2,
        icon: AppIcons.inconclusive,
        shortLabel: S.toneInconclusiveShort,
        longLabel: S.stateInconclusive,
      ),
      RiskTone.checklistOnly => RiskStyle(
        mark: p.textSecondary,
        solidFill: p.bg,
        onSolid: p.textSecondary,
        dashed: false,
        outlineWidth: Borders.hairline,
        icon: AppIcons.checklistOnly,
        shortLabel: S.toneChecklistOnlyShort,
        longLabel: S.stateChecklistOnly,
      ),
      RiskTone.insufficient => RiskStyle(
        mark: p.textSecondary,
        solidFill: p.bg,
        onSolid: p.textSecondary,
        dashed: true,
        outlineWidth: 0,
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

  /// Solid outline of the large block (0 = none). Inconclusive is the only
  /// tone with a heavy outline; its colour is [onSolid].
  final double outlineWidth;
  final IconData icon;
  final String shortLabel;
  final String longLabel;
}

enum VerdictBadgeSize { small, medium, large }

/// Risk-state badge. No translucent tints anywhere:
///
/// - small / medium: neutral outlined container, the state glyph in its
///   colour, the label in primary text (a status marker, as in table rows).
/// - large: the result block, drawn per [RiskStyle] (fill, outline, dash).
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
    final muted = tone == RiskTone.insufficient || tone == RiskTone.checklistOnly;
    final textColor = large ? s.onSolid : (muted ? p.textSecondary : p.textPrimary);
    final fill = large ? s.solidFill : Colors.transparent;
    final outline = s.dashed
        ? null
        : large
        ? (s.outlineWidth > 0
              ? Border.all(
                  color: tone == RiskTone.checklistOnly ? p.border : s.onSolid,
                  width: s.outlineWidth,
                )
              : null)
        : Border.all(color: p.border);

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(s.icon, size: iconSize, color: glyph),
        SizedBox(width: large ? Space.x3 : Space.x1 + 2),
        Flexible(
          child: Text(
            text,
            style: style.copyWith(color: textColor),
            // The large block is the result itself: wrap, never cut it short.
            overflow: large ? null : TextOverflow.ellipsis,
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
