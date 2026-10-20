import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../icons.dart';
import '../theme.dart';
import '../tokens.dart';
import 'chip.dart';
import 'surfaces.dart';

/// Visual state of one LESS checklist item.
enum LessRowState { flagged, notFlagged, notMeasurable }

/// One LESS item: number, name, state (icon + label + colour), points, and an
/// optional "Estimated" tag for single-view sagittal items. Tapping jumps the
/// player to the item's frame.
///
/// Uses a LayoutBuilder for its narrow layout, so do not place it inside
/// IntrinsicHeight/IntrinsicWidth (LayoutBuilder cannot report intrinsic sizes).
class LessItemRow extends StatefulWidget {
  const LessItemRow({
    super.key,
    required this.number,
    required this.name,
    required this.state,
    this.points = 0,
    this.estimated = false,
    this.ruleTag,
    this.ruleTagNote,
    this.legTag,
    this.notMeasurableLabel,
    this.frame,
    this.onTap,
    this.onHover,
    this.selected = false,
  });

  final int number;
  final String name;
  final LessRowState state;

  /// Error points contributed to the LESS score (0, 1 or 2).
  final int points;
  final bool estimated;

  /// The rule's status (e.g. "Provisional") when it is not simply the
  /// published criterion; shown as a chip with [ruleTagNote] as its tooltip.
  final String? ruleTag;
  final String? ruleTagNote;

  /// The leg an item was scored from when only one foot landed, e.g. "Right leg only".
  final String? legTag;

  /// Replaces "Not measurable" when an item wasn't assessed for a stated reason.
  final String? notMeasurableLabel;
  final int? frame;
  final VoidCallback? onTap;

  /// Pointer hover in and out, e.g. to point at the item's joints elsewhere.
  final ValueChanged<bool>? onHover;
  final bool selected;

  @override
  State<LessItemRow> createState() => _LessItemRowState();
}

class _LessItemRowState extends State<LessItemRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (IconData icon, Color fg, String label) = switch (widget.state) {
      LessRowState.flagged => (AppIcons.lessFlagged, p.elevated, S.lessFlagged),
      LessRowState.notFlagged => (AppIcons.lessNotFlagged, p.textSecondary, S.lessNotFlagged),
      LessRowState.notMeasurable => (
        AppIcons.lessNotMeasurable,
        p.textSecondary,
        widget.notMeasurableLabel ?? S.lessNotMeasurable,
      ),
    };
    final measurable = widget.state != LessRowState.notMeasurable;
    final interactive = widget.onTap != null;

    final bg = widget.selected || (_hovered && interactive) ? p.subtle : Colors.transparent;

    final number = SizedBox(
      width: 28,
      child: Text(
        widget.number.toString().padLeft(2, '0'),
        style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
      ),
    );
    final name = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.x2,
      runSpacing: 2,
      children: [
        Text(
          widget.name,
          style: TypeScale.body.copyWith(color: measurable ? p.textPrimary : p.textSecondary),
        ),
        if (widget.ruleTag case final tag?) AppChip(label: tag, dense: true, tooltip: widget.ruleTagNote),
        if (widget.legTag case final leg?) AppChip(label: leg, dense: true),
        if (widget.estimated)
          const AppChip(label: S.lessEstimated, dense: true, tooltip: S.lessEstimatedTooltip),
      ],
    );
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: fg),
        const SizedBox(width: Space.x1 + 2),
        Flexible(
          child: Text(
            label,
            style: (widget.state == LessRowState.flagged ? TypeScale.smallStrong : TypeScale.small).copyWith(
              color: fg,
            ),
          ),
        ),
        if (widget.state == LessRowState.flagged) ...[
          const SizedBox(width: Space.x2),
          Text(S.lessPoints(widget.points), style: TypeScale.small.tabular.copyWith(color: p.textSecondary)),
        ],
      ],
    );
    final chevron = SizedBox(
      width: 24,
      child: interactive
          ? AnimatedOpacity(
              opacity: _hovered || _focused || widget.selected ? 1 : 0,
              duration: context.motion(Motion.fast),
              child: Icon(AppIcons.chevronRight, size: 16, color: p.textSecondary),
            )
          : null,
    );

    // Narrow: the state drops under the item name so long names and
    // "Not measurable in this view" never compete for one line.
    final content = LayoutBuilder(
      builder: (context, c) => c.maxWidth < 460
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                number,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      name,
                      const SizedBox(height: Space.x1),
                      status,
                    ],
                  ),
                ),
                chevron,
              ],
            )
          : Row(
              children: [
                number,
                Expanded(child: name),
                const SizedBox(width: Space.x3),
                status,
                chevron,
              ],
            ),
    );

    Widget row = AnimatedContainer(
      duration: context.motion(Motion.fast),
      curve: Motion.standard,
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: Space.x2, vertical: Space.x2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: _focused ? p.focusRing : Colors.transparent, width: Borders.focusRing),
      ),
      child: content,
    );
    // Selection: neutral fill plus an accent rule on the left, never a tint.
    if (widget.selected) {
      row = CustomPaint(
        foregroundPainter: AccentBarPainter(color: p.accentText),
        child: row,
      );
    }

    final semantics = StringBuffer(S.lessItemSemantics(widget.number, widget.name, label));
    if (widget.state == LessRowState.flagged) semantics.write(', ${S.lessPoints(widget.points)}');
    if (widget.ruleTag case final tag?) semantics.write(', $tag');
    if (widget.legTag case final leg?) semantics.write(', $leg');
    if (widget.estimated) semantics.write(', ${S.lessEstimated}');

    if (interactive) {
      row = FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) {
          setState(() => _hovered = v);
          widget.onHover?.call(v);
        },
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap!())},
        child: GestureDetector(onTap: widget.onTap, child: row),
      );
      if (widget.frame != null) {
        row = Tooltip(
          message: S.lessJumpToFrame(widget.frame!),
          waitDuration: const Duration(milliseconds: 600),
          child: row,
        );
      }
    }
    return Semantics(
      label: semantics.toString(),
      button: interactive,
      selected: widget.selected,
      excludeSemantics: true,
      child: row,
    );
  }
}
