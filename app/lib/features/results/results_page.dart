import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/session.dart';
import '../../app/shell.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';
import 'curves_card.dart';
import 'drivers_card.dart';
import 'failure_card.dart';
import 'less_card.dart';
import 'player.dart';
import 'quality_card.dart';
import 'reveal_plan.dart';
import 'score_card.dart';

class ResultsPage extends ConsumerWidget {
  const ResultsPage({super.key, required this.id, this.reveal = false});

  final String id;

  /// True when a run has just handed over: play the result reveal (D-031).
  /// Opening a result from the session list shows it at rest.
  final bool reveal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(sessionProvider).where((r) => r.id == id).firstOrNull;
    if (result == null) {
      // Results live only in this tab's memory; an old link after a reload
      // lands here instead of on a broken page.
      return ShellPage(
        child: EmptyState(
          icon: AppIcons.session,
          title: S.trialNotFoundTitle,
          body: S.trialNotFoundBody,
          action: AppButton.primary(label: S.backHome, onPressed: () => context.go(Routes.home)),
        ),
      );
    }
    return _ResultsView(key: ValueKey(result.id), result: result, reveal: reveal);
  }
}

class _ResultsView extends StatefulWidget {
  const _ResultsView({super.key, required this.result, required this.reveal});

  final ScreeningResult result;
  final bool reveal;

  @override
  State<_ResultsView> createState() => _ResultsViewState();
}

class _ResultsViewState extends State<_ResultsView> {
  late final PlaybackController _playback = PlaybackController(
    length: widget.result.pose.frameCount < 1 ? 1 : widget.result.pose.frameCount,
    fps: widget.result.pose.fps,
    // Open on contact, or for a failed trial on the first failed frame.
    initialFrame: widget.result.events?.icFrame ?? widget.result.quality.spans.firstOrNull?.startFrame ?? 0,
  );

  /// The LESS item in focus, shared by the checklist and the player.
  final ValueNotifier<LessItem?> _focusItem = ValueNotifier(null);
  final _playerKey = GlobalKey();
  int? _reviewIndex;

  late final _flagged =
      widget.result.explanation?.less.items
          .where((row) => row.state == LessItemState.flagged && row.frame != null)
          .toList() ??
      const <LessItemResult>[];

  void _review(int index) {
    final row = _flagged[index];
    _playback
      ..pause()
      ..seek(row.frame!);
    _focusItem.value = row.item;
    setState(() => _reviewIndex = index);
  }

  void _startReview() {
    _review(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final player = _playerKey.currentContext;
      if (player != null) Scrollable.ensureVisible(player, duration: context.motion(Motion.base));
    });
  }

  @override
  void dispose() {
    _focusItem.dispose();
    _playback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final width = MediaQuery.sizeOf(context).width;
    final explanation = r.explanation;
    final events = r.events;
    final series = r.kinematics;

    Widget verdict = r.state == ScoreState.unableToAssess
        ? FailureCard(result: r, controller: _playback)
        : ScoreCard(
            result: r,
            onReviewFrames: r.reviewSuggested && _flagged.isNotEmpty ? _startReview : null,
          );
    final index = _reviewIndex;
    Widget player = ResultPlayer(
      key: _playerKey,
      result: r,
      controller: _playback,
      focusItem: _focusItem,
      reviewItem: index == null ? null : _flagged[index].item,
      reviewControls: index == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    S.reviewProgress(_flagged[index], index + 1, _flagged.length),
                    style: TypeScale.smallStrong.copyWith(color: context.palette.textPrimary),
                  ),
                ),
                Wrap(
                  spacing: Space.x2,
                  children: [
                    AppButton.ghost(
                      label: S.previousFlaggedItem,
                      leadingIcon: AppIcons.chevronLeft,
                      size: AppButtonSize.small,
                      onPressed: index > 0 ? () => _review(index - 1) : null,
                    ),
                    AppButton.ghost(
                      label: S.nextFlaggedItem,
                      trailingIcon: AppIcons.chevronRight,
                      size: AppButtonSize.small,
                      onPressed: index + 1 < _flagged.length ? () => _review(index + 1) : null,
                    ),
                  ],
                ),
              ],
            ),
    );
    final quality = QualityCard(result: r);

    Widget pair(Widget a, Widget b, {int flexA = 1, int flexB = 1, double sideBySideFrom = 1000}) {
      if (width < sideBySideFrom) {
        return Column(
          children: [
            a,
            const SizedBox(height: Space.x4),
            b,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: flexA, child: a),
          const SizedBox(width: Space.x4),
          Expanded(flex: flexB, child: b),
        ],
      );
    }

    // Cards enter in reading order, one stagger step apart. The score card's
    // own sequence (count, range, state) runs inside the first slot.
    Widget enter(int slot, Widget child) => RevealIn(start: RevealPlan.card(slot), child: child);
    verdict = enter(0, verdict);
    player = enter(1, player);

    // The window width includes the nav rail, so at a 1280 px projector the
    // content is about 1000 px. Below the max content width the score card
    // gets half, not a third: it is the result, and must read from the back
    // of a room. (The Report action sits in the top bar, D-031 Phase 3.)
    final wide = width >= Layout.contentMaxWidth;
    return ShellPage(
      child: Reveal(
        enabled: widget.reveal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // On a phone the top bar has no room for it (see AppShell).
            if (width < Layout.compact) ...[
              Align(
                alignment: Alignment.centerRight,
                child: AppButton(
                  label: S.reportOpen,
                  leadingIcon: AppIcons.report,
                  onPressed: () => context.go(Routes.reportFor(r.id)),
                ),
              ),
              const SizedBox(height: Space.x3),
            ],
            pair(verdict, player, flexB: wide ? 2 : 1),
            if (explanation != null && events != null) ...[
              const SizedBox(height: Space.x4),
              // Single view has no estimate, so nothing moved it: no drivers.
              // Side by side only when a checklist row fits on one line
              // (LessItemRow wraps below 460 px); otherwise stacked, so the
              // 17-row checklist doesn't leave a void beside 5 drivers.
              if (r.score.hasEstimate)
                pair(
                  sideBySideFrom: Layout.contentMaxWidth,
                  enter(2, DriversCard(explanation: explanation, events: events, controller: _playback)),
                  enter(
                    3,
                    LessCard(
                      less: explanation.less,
                      bias: checklistBiasFor(r),
                      controller: _playback,
                      focus: _focusItem,
                    ),
                  ),
                )
              else
                enter(
                  2,
                  LessCard(
                    less: explanation.less,
                    bias: checklistBiasFor(r),
                    controller: _playback,
                    focus: _focusItem,
                  ),
                ),
            ],
            if (series != null && events != null) ...[
              const SizedBox(height: Space.x4),
              enter(4, CurvesCard(series: series, events: events, controller: _playback)),
            ],
            const SizedBox(height: Space.x4),
            enter(5, quality),
          ],
        ),
      ),
    );
  }
}
