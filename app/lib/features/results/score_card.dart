import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';

/// "Estimated mocap-rule LESS score" (D-018): the estimate on a 0..19 scale
/// with its range and the cut-off, the state in words + icon + style, and how
/// to read it. Single view shows the checklist-only state and no scale.
class ScoreCard extends StatelessWidget {
  const ScoreCard({super.key, required this.result});

  final ScreeningResult result;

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
          if (s.hasEstimate) ...[_ScoreFigure(score: s), const SizedBox(height: Space.x3)],
          // The state appears only once the count and range have landed, so
          // no number on the way is shown beside a state it would not give.
          RevealIn(
            start: s.hasEstimate ? _stateAt : Duration.zero,
            length: Motion.fast,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VerdictBadge(tone: toneOf(r.state), size: VerdictBadgeSize.large),
                const SizedBox(height: Space.x4),
                Text(stateBodyFor(r), style: TypeScale.body.copyWith(color: p.textPrimary)),
              ],
            ),
          ),
          const SizedBox(height: Space.x4),
          Wrap(
            spacing: Space.x4,
            runSpacing: Space.x2,
            children: [AppChip(label: S.captureName(r.config), icon: AppIcons.camera)],
          ),
          if (r.config == CaptureConfig.singleViewFrontal) ...[
            const SizedBox(height: Space.x3),
            const Callout(body: S.singleViewNote),
          ],
          if (r.oneFootLanding case final landed?) ...[
            const SizedBox(height: Space.x3),
            OneFootNotice(landed: landed),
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

/// Only one foot's landing was detected (D-033): what that means, then how to refilm, in
/// the failure card's order.
class OneFootNotice extends StatelessWidget {
  const OneFootNotice({super.key, required this.landed});

  final ParticipantSide landed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      key: const ValueKey('one-foot-notice'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Callout(tone: CalloutTone.info, title: S.oneFootTitle(landed), body: S.oneFootBody),
        const SizedBox(height: Space.x3),
        const SectionLabel(S.failHowToRecord),
        const SizedBox(height: Space.x2),
        for (final (i, tip) in S.oneFootTips.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Space.x1),
            child: Text('${i + 1}. $tip', style: TypeScale.small.copyWith(color: p.textPrimary)),
          ),
      ],
    );
  }
}

// Reveal order inside the score card (D-031 5): the point travels and the
// estimate counts up, then the range grows out of the point, then the state.
const Duration _countFor = Motion.slow;
const Duration _rangeFor = Motion.base;
final Duration _stateAt = _countFor + _rangeFor;

/// The scale and the "3.2 (range 0.9 to 6.2)" line, driven by the screen's
/// reveal clock. At rest (no reveal, reduced motion, or finished) it is the
/// plain figure and the plain line.
class _ScoreFigure extends StatelessWidget {
  const _ScoreFigure({required this.score});

  final ScoreEstimate score;

  @override
  Widget build(BuildContext context) {
    final clock = Reveal.maybeOf(context);
    final figure = clock == null
        ? _at(context, 1, 1)
        : AnimatedBuilder(
            animation: clock,
            builder: (context, _) => _at(
              context,
              Reveal.slice(clock.value, Duration.zero, _countFor, Motion.emphasized),
              Reveal.slice(clock.value, _countFor, _rangeFor),
            ),
          );
    return RepaintBoundary(child: figure);
  }

  /// [count]: 0..1 of the point's travel from 0 to the estimate.
  /// [range]: 0..1 of the whisker growing out of the point to its ends.
  Widget _at(BuildContext context, double count, double range) {
    final p = context.palette;
    final s = score;
    final estimate = s.estimate! * count;
    final settled = count == 1 && range == 1;
    final style = TypeScale.h2.tabular.copyWith(color: p.textPrimary);

    // Counts at the precision the line shows (one decimal, via points()); the
    // range text fades in with the whisker. Screen readers get the final line.
    final full = scoreText(s);
    final head = points(s.estimate!);
    final line = settled || !full.startsWith(head)
        ? Text(full, style: style)
        : Semantics(
            label: full,
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: points(estimate)),
                  TextSpan(
                    text: full.substring(head.length),
                    style: TextStyle(color: p.textPrimary.withValues(alpha: range)),
                  ),
                ],
              ),
              style: style,
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScoreScale(
          max: lessMaxScore,
          estimate: estimate,
          lower: lerpDouble(estimate, s.lower!, range)!,
          upper: lerpDouble(estimate, s.upper!, range)!,
          cutoff: s.cutoff,
          cutoffLabel: S.scaleCutoff(s.cutoff),
          semanticLabel: S.scoreScaleLabel(points(s.estimate!), points(s.lower!), points(s.upper!), s.cutoff),
        ),
        const SizedBox(height: Space.x3),
        line,
      ],
    );
  }
}

class _HowToRead extends StatefulWidget {
  const _HowToRead({required this.delegate});

  /// The run's pose delegate: the range width it describes is that delegate's.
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
