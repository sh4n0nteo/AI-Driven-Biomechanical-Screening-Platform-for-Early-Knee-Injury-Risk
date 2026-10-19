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
          if (s.hasEstimate) ...[
            ScoreScale(
              max: lessMaxScore,
              estimate: s.estimate!,
              lower: s.lower!,
              upper: s.upper!,
              cutoff: s.cutoff,
              cutoffLabel: S.scaleCutoff(s.cutoff),
              semanticLabel: S.scoreScaleLabel(
                points(s.estimate!),
                points(s.lower!),
                points(s.upper!),
                s.cutoff,
              ),
            ),
            const SizedBox(height: Space.x3),
            Text(scoreText(s), style: TypeScale.h2.tabular.copyWith(color: p.textPrimary)),
            const SizedBox(height: Space.x3),
          ],
          VerdictBadge(tone: toneOf(r.state), size: VerdictBadgeSize.large),
          const SizedBox(height: Space.x4),
          Text(stateBody(r.state), style: TypeScale.body.copyWith(color: p.textPrimary)),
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
          const SizedBox(height: Space.x5),
          _HowToRead(delegate: r.provenance.delegate.delegate),
          const SizedBox(height: Space.x3),
          const Disclaimer(),
        ],
      ),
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
