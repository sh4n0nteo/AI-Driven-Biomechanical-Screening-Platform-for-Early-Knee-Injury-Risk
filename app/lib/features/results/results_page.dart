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
import 'score_card.dart';

class ResultsPage extends ConsumerWidget {
  const ResultsPage({super.key, required this.id});

  final String id;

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
    return _ResultsView(key: ValueKey(result.id), result: result);
  }
}

class _ResultsView extends StatefulWidget {
  const _ResultsView({super.key, required this.result});

  final ScreeningResult result;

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

  @override
  void dispose() {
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

    final verdict = r.state == ScoreState.unableToAssess
        ? FailureCard(result: r, controller: _playback)
        : ScoreCard(result: r);
    final player = ResultPlayer(result: r, controller: _playback);
    final quality = QualityCard(result: r);

    Widget pair(Widget a, Widget b, {int flexA = 1, int flexB = 1}) {
      if (width < 1000) {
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

    final wide = width >= Layout.expanded;
    return ShellPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: AppButton(
              label: S.reportOpen,
              leadingIcon: AppIcons.report,
              onPressed: () => context.go(Routes.reportFor(r.id)),
            ),
          ),
          const SizedBox(height: Space.x3),
          pair(verdict, player, flexB: wide ? 2 : 1),
          if (explanation != null && events != null) ...[
            const SizedBox(height: Space.x4),
            // Single view has no estimate, so nothing moved it: no drivers.
            if (r.score.hasEstimate)
              pair(
                DriversCard(explanation: explanation, events: events, controller: _playback),
                LessCard(less: explanation.less, bias: checklistBiasFor(r), controller: _playback),
              )
            else
              LessCard(less: explanation.less, bias: checklistBiasFor(r), controller: _playback),
          ],
          if (series != null && events != null) ...[
            const SizedBox(height: Space.x4),
            CurvesCard(series: series, events: events, controller: _playback),
          ],
          const SizedBox(height: Space.x4),
          quality,
        ],
      ),
    );
  }
}
