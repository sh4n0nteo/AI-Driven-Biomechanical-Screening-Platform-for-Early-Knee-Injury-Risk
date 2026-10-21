import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';
import 'reveal_plan.dart';

/// The 17 LESS items grouped by phase, scored on the video. Tapping an item
/// shows its frame. Its total is shown with its measured bias, never as the
/// result (D-018).
class LessCard extends StatefulWidget {
  const LessCard({super.key, required this.less, required this.bias, required this.controller, this.focus});

  final LessResult less;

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
    final p = context.palette;
    final less = widget.less;
    final clock = Reveal.maybeOf(context);
    // Rows cascade in reading order (grouped by phase), not by item number.
    final order = [for (final group in LessGroup.values) ...less.items.where((r) => r.item.group == group)];
    final index = {for (final (i, r) in order.indexed) r.item: i};
    String subtitle(int errors) => less.isPartial
        ? '${S.checklistErrors(errors)} · ${S.lessMeasurableLine(less.measurableCount)}'
        : S.checklistErrors(errors);
    // The error count ticks up as the cascade passes each flagged row; the
    // final line is what assistive technology reads.
    final counter = clock == null
        ? Text(subtitle(less.score))
        : Semantics(
            label: subtitle(less.score),
            excludeSemantics: true,
            child: AnimatedBuilder(
              animation: clock,
              builder: (_, _) {
                final now = Reveal.totalOf(context) * clock.value;
                final passed = order
                    .where(
                      (r) => r.state == LessItemState.flagged && RevealPlan.lessRow(index[r.item]!) <= now,
                    )
                    .fold(0, (a, r) => a + r.points);
                return Text(subtitle(clock.value == 1 ? less.score : passed));
              },
            ),
          );
    return AppCard(
      title: S.lessChecklist,
      subtitleView: counter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
              // Rows cascade in after the card has started to appear (D-033);
              // a flagged row gets one sweep of the risk colour once it is in.
              // At rest without a reveal.
              RevealIn(
                start: RevealPlan.lessRow(index[r.item]!),
                length: Motion.fast,
                lift: Space.x2,
                child: _Sweep(
                  progress: clock != null && r.state == LessItemState.flagged
                      ? Reveal.drive(clock, RevealPlan.lessSweep(index[r.item]!), Motion.base + Motion.fast)
                      : null,
                  color: p.elevated,
                  child: LessItemRow(
                    number: r.item.number,
                    name: S.lessItems[r.item.number - 1],
                    state: rowStateOf(r.state),
                    points: r.points,
                    estimated:
                        r.basis == MeasurementBasis.estimated && r.state != LessItemState.notMeasurable,
                    ruleTag: r.item.source == LessItemSource.published ? null : S.tagLabel(r.item.source),
                    ruleTagNote: S.basisNote(r.item.basis),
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
              ),
          ],
        ],
      ),
    );
  }
}

/// A flagged row's one-time sweep (D-033): a 2 px bar of the risk colour runs
/// along the row's foot, then fades. Painted over the row from the reveal
/// clock, so the row itself never rebuilds. Nothing without [progress].
class _Sweep extends StatelessWidget {
  const _Sweep({required this.progress, required this.color, required this.child});

  final Animation<double>? progress;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = progress;
    if (t == null) return child;
    return CustomPaint(foregroundPainter: _SweepPainter(t, color), child: child);
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t, this.color) : super(repaint: t);

  final Animation<double> t;
  final Color color;

  // The run takes the first 5/8 of the slice (Motion.base), the fade the rest
  // (Motion.fast).
  static const double _run = 5 / 8;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v <= 0 || v >= 1) return;
    final run = (v / _run).clamp(0.0, 1.0);
    final alpha = v <= _run ? 1.0 : 1 - (v - _run) / (1 - _run);
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - 2, size.width * run, 2),
      Paint()..color = color.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t || old.color != color;
}
