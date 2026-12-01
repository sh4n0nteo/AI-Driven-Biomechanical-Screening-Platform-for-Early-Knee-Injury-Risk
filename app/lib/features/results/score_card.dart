import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';

/// "Estimated mocap-rule LESS score" (D-018, D-038): the estimate on a 0..19
/// scale with the cut-off and a line on its typical error, the state in words + icon + style, and how
/// to read it. Single view shows the checklist-only state and no scale.
class ScoreCard extends StatelessWidget {
  const ScoreCard({super.key, required this.result, this.onReviewFrames});

  final ScreeningResult result;
  final VoidCallback? onReviewFrames;

  /// The estimate's number, for tests (it no longer carries a "(range" tag).
  static const estimateKey = Key('score-estimate');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = result;
    final s = r.score;

    return AppCard(
      title: S.scoreTitle,
      subtitle: S.scoreSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.hasEstimate) ...[_ScoreFigure(result: r), const SizedBox(height: Space.x3)],
          // The state appears only once the count has landed, so
          // no number on the way is shown beside a state it would not give.
          RevealIn(
            start: s.hasEstimate ? _stateAt : Duration.zero,
            length: Motion.fast,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VerdictBadge(tone: toneOf(r.state), size: VerdictBadgeSize.large),
                const SizedBox(height: Space.x4),
                Text(stateBody(r.state), style: TypeScale.body.copyWith(color: p.textPrimary)),
              ],
            ),
          ),
          const SizedBox(height: Space.x4),
          Wrap(
            spacing: Space.x4,
            runSpacing: Space.x2,
            children: [AppChip(label: S.captureName(r.config), icon: AppIcons.camera)],
          ),
          if (r.reviewSuggested) ...[
            const SizedBox(height: Space.x3),
            Callout(
              title: S.reviewFramesTitle,
              body: S.checklistReviewBody(r),
              tone: CalloutTone.info,
              actions: [
                if (onReviewFrames != null)
                  AppButton(
                    label: S.reviewFramesAction,
                    onPressed: onReviewFrames,
                    size: AppButtonSize.small,
                  ),
              ],
            ),
          ],
          if (r.config == CaptureConfig.singleViewFrontal) ...[
            const SizedBox(height: Space.x3),
            const Callout(body: S.singleViewNote),
          ],
          const SizedBox(height: Space.x5),
          _HowToRead(delegate: r.provenance.delegate.delegate),
          const SizedBox(height: Space.x3),
          const Disclaimer(),
        ],
      ),
    );
  }
}

// Reveal order inside the score card (D-031 5): the point travels and the
// estimate counts up, then the state.
const Duration _countFor = Motion.slow;
const Duration _stateAt = _countFor;

/// The scale, the "3.2" line and its typical-error disclaimer (D-038), driven
/// by the screen's reveal clock. At rest (no reveal, reduced motion, or
/// finished) it is the plain figure.
class _ScoreFigure extends StatelessWidget {
  const _ScoreFigure({required this.result});

  final ScreeningResult result;

  @override
  Widget build(BuildContext context) {
    final clock = Reveal.maybeOf(context);
    final figure = clock == null
        ? _at(context, 1)
        : AnimatedBuilder(
            animation: clock,
            builder: (context, _) =>
                _at(context, Reveal.slice(clock.value, Duration.zero, _countFor, Motion.emphasized)),
          );
    return RepaintBoundary(child: figure);
  }

  /// [count]: 0..1 of the point's travel from 0 to the estimate.
  Widget _at(BuildContext context, double count) {
    final p = context.palette;
    final s = result.score;
    final estimate = s.estimate! * count;
    // Counts at the precision the line shows (one decimal, via points()).
    // Screen readers get the final number.
    final full = scoreText(s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScoreScale(
          max: lessMaxScore,
          estimate: estimate,
          cutoff: s.cutoff,
          cutoffLabel: S.scaleCutoff(s.cutoff),
          semanticLabel: S.scoreScaleLabel(full, s.cutoff),
        ),
        const SizedBox(height: Space.x3),
        Semantics(
          label: full,
          excludeSemantics: true,
          child: Text(
            points(estimate),
            key: ScoreCard.estimateKey,
            style: TypeScale.h2.tabular.copyWith(color: p.textPrimary),
          ),
        ),
        const SizedBox(height: Space.x1),
        Text(marginText(result), style: TypeScale.small.copyWith(color: p.textSecondary)),
      ],
    );
  }
}

class _HowToRead extends StatefulWidget {
  const _HowToRead({required this.delegate});

  /// The run's pose delegate: the typical error it describes is that delegate's.
  final PoseDelegate delegate;

  @override
  State<_HowToRead> createState() => _HowToReadState();
}

class _HowToReadState extends State<_HowToRead> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: _open,
          child: AppButton.ghost(
            label: S.howToReadTitle,
            leadingIcon: AppIcons.help,
            trailingIcon: _open ? AppIcons.chevronUp : AppIcons.chevronDown,
            onPressed: () => setState(() => _open = !_open),
          ),
        ),
        AnimatedSize(
          duration: context.motion(Motion.base),
          curve: Motion.standard,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(Space.x3, Space.x2, Space.x3, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final line in S.howToRead(ModelEval.current, widget.delegate))
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.x2),
                          child: Text(line, style: TypeScale.small.copyWith(color: p.textSecondary)),
                        ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
