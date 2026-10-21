import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';

/// The 17 LESS items grouped by phase, scored on the video. Tapping an item
/// shows its frame. Its total is shown with its measured bias, never as the
/// result (D-018).
class LessCard extends StatefulWidget {
  const LessCard({
    super.key,
    required this.less,
    required this.bias,
    required this.controller,
    this.focus,
    this.oneFoot = false,
  });

  final LessResult less;

  /// Only one foot landed (D-033): no total and no bias line (both are about the total),
  /// just the flagged items.
  final bool oneFoot;

  /// The checklist's bias against mocap-rule LESS on test data, this view.
  final double bias;
  final PlaybackController controller;

  /// The item in focus (hovered, else selected), so the player can ring its
  /// joints.
  final ValueNotifier<LessItem?>? focus;

  @override
  State<LessCard> createState() => _LessCardState();
}

class _LessCardState extends State<LessCard> {
  LessItem? _selected;
  LessItem? _hovered;

  void _sync() => widget.focus?.value = _hovered ?? _selected;

  @override
  Widget build(BuildContext context) {
    final less = widget.less;
    return AppCard(
      title: S.lessChecklist,
      subtitle: widget.oneFoot
          ? S.lessFlaggedItems(flaggedNumbers(less))
          : less.isPartial
          ? '${S.checklistErrors(less.score)} · ${S.lessMeasurableLine(less.measurableCount)}'
          : S.checklistErrors(less.score),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.oneFoot)
            Padding(
              padding: const EdgeInsets.only(left: Space.x2, right: Space.x2, bottom: Space.x1),
              child: Text(
                S.checklistBias(widget.bias),
                style: TypeScale.small.copyWith(color: context.palette.textSecondary),
              ),
            ),
          for (final group in LessGroup.values) ...[
            Padding(
              padding: const EdgeInsets.only(top: Space.x3, bottom: Space.x1, left: Space.x2),
              child: SectionLabel(S.lessGroup(group)),
            ),
            for (final r in less.items.where((r) => r.item.group == group))
              // Rows stagger in by item number, after the card has started to
              // appear (slot 3 of the results reveal); at rest without one.
              RevealIn(
                start: Motion.stagger * (3 + r.item.number),
                length: Motion.fast,
                child: LessItemRow(
                  number: r.item.number,
                  name: S.lessItems[r.item.number - 1],
                  state: rowStateOf(r.state),
                  points: r.points,
                  estimated: r.basis == MeasurementBasis.estimated && r.state != LessItemState.notMeasurable,
                  ruleTag: r.item.source == LessItemSource.published ? null : S.tagLabel(r.item.source),
                  ruleTagNote: S.basisNote(r.item.basis),
                  legTag: r.leg == null ? null : S.lessLegOnly(r.leg!),
                  notMeasurableLabel: r.needsBothFeet ? S.lessNeedsBothFeet : null,
                  frame: r.frame == null ? null : r.frame! + 1,
                  selected: _selected == r.item,
                  onHover: (v) {
                    if (v) {
                      _hovered = r.item;
                    } else if (_hovered == r.item) {
                      _hovered = null;
                    }
                    _sync();
                  },
                  onTap: r.frame == null
                      ? null
                      : () {
                          setState(() => _selected = r.item);
                          _sync();
                          widget.controller
                            ..pause()
                            ..seek(r.frame!);
                        },
                ),
              ),
          ],
        ],
      ),
    );
  }
}
