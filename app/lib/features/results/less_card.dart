import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';

/// The 17 LESS items grouped by phase. Tapping an item shows its frame.
class LessCard extends StatefulWidget {
  const LessCard({super.key, required this.less, required this.controller});

  final LessResult less;
  final PlaybackController controller;

  @override
  State<LessCard> createState() => _LessCardState();
}

class _LessCardState extends State<LessCard> {
  LessItem? _selected;

  @override
  Widget build(BuildContext context) {
    final less = widget.less;
    return AppCard(
      title: S.lessChecklist,
      subtitle: less.isPartial
          ? '${S.lessScoreLine(less.score)} · ${S.lessMeasurableLine(less.measurableCount)}'
          : S.lessScoreLine(less.score),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final group in LessGroup.values) ...[
            Padding(
              padding: const EdgeInsets.only(top: Space.x3, bottom: Space.x1, left: Space.x2),
              child: SectionLabel(S.lessGroup(group)),
            ),
            for (final r in less.items.where((r) => r.item.group == group))
              LessItemRow(
                number: r.item.number,
                name: S.lessItems[r.item.number - 1],
                state: rowStateOf(r.state),
                points: r.points,
                estimated: r.basis == MeasurementBasis.estimated && r.state != LessItemState.notMeasurable,
                ruleTag: r.item.source == LessItemSource.published ? null : S.tagLabel(r.item.source),
                ruleTagNote: S.basisNote(r.item.basis),
                frame: r.frame == null ? null : r.frame! + 1,
                selected: _selected == r.item,
                onTap: r.frame == null
                    ? null
                    : () {
                        setState(() => _selected = r.item);
                        widget.controller
                          ..pause()
                          ..seek(r.frame!);
                      },
              ),
          ],
        ],
      ),
    );
  }
}
