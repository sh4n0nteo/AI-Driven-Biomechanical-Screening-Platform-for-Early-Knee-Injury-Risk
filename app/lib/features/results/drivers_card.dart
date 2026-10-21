import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';
import 'reveal_plan.dart';

/// "What moved the estimate": ranked signed attributions in score points,
/// top 5 by default.
class DriversCard extends StatefulWidget {
  const DriversCard({super.key, required this.explanation, required this.events, required this.controller});

  final Explanation explanation;
  final LandingEvents events;
  final PlaybackController controller;

  @override
  State<DriversCard> createState() => _DriversCardState();
}

class _DriversCardState extends State<DriversCard> {
  static const _collapsed = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ranked = widget.explanation.ranked;
    final shown = _all ? ranked : ranked.take(_collapsed).toList();
    final maxAbs = ranked.isEmpty ? 0.0 : ranked.first.value.abs();
    return AppCard(
      title: S.driversTitle,
      trailing: const AttributionLegend(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < shown.length; i++)
            Builder(
              builder: (context) {
                final a = shown[i];
                final (value, unit) = attributionValue(a);
                final frame = attributionFrame(a, widget.events);
                final clock = Reveal.maybeOf(context);
                final start = RevealPlan.driverBar(i);
                return RevealIn(
                  start: start,
                  length: Motion.fast,
                  lift: Space.x2,
                  child: AttributionRow(
                    grow: clock == null ? null : Reveal.drive(clock, start, Motion.long, Motion.emphasized),
                    rank: i + 1,
                    sentence: attributionSentence(a),
                    value: value,
                    unit: unit,
                    attribution: a.value,
                    maxAbsAttribution: maxAbs,
                    onTap: frame == null
                        ? null
                        : () => widget.controller
                            ..pause()
                            ..seek(frame),
                  ),
                );
              },
            ),
          if (ranked.length > _collapsed)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton.ghost(
                label: _all ? S.showFewer : S.showAll,
                trailingIcon: _all ? AppIcons.chevronUp : AppIcons.chevronDown,
                size: AppButtonSize.small,
                onPressed: () => setState(() => _all = !_all),
              ),
            ),
          const SizedBox(height: Space.x3),
          Text(
            S.driversCaveat(ModelEval.current.subjects),
            style: TypeScale.small.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: Space.x2),
          Text(
            S.attributionFootnote(
              widget.explanation.baseValue.toStringAsFixed(2),
              widget.explanation.outputScore.toStringAsFixed(2),
            ),
            style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}
