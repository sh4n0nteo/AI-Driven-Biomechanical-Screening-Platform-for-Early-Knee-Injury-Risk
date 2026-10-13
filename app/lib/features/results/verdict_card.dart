import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';

class VerdictCard extends StatelessWidget {
  const VerdictCard({super.key, required this.result});

  final ScreeningResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = result;
    final less = r.explanation?.less;
    final body = switch (r.verdict) {
      Verdict.elevatedPattern => S.verdictElevatedBody,
      Verdict.noElevatedPattern => S.verdictTypicalBody,
      Verdict.unableToAssess => S.unableBody,
    };
    final score = r.risk.score;
    final band = r.risk.band;

    return AppCard(
      title: S.resultsVerdict,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VerdictBadge(tone: toneOf(r.verdict), size: VerdictBadgeSize.large),
          const SizedBox(height: Space.x4),
          Text(body, style: TypeScale.body.copyWith(color: p.textPrimary)),
          const SizedBox(height: Space.x4),
          Wrap(
            spacing: Space.x4,
            runSpacing: Space.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (band != null && score != null)
                ConfidenceMeter(
                  level: levelOf(band),
                  scoreTooltip: S.calibratedScoreTooltip(score.toStringAsFixed(2)),
                ),
              AppChip(label: S.captureName(r.config), icon: AppIcons.camera),
            ],
          ),
          if (r.checklistDisagrees) ...[
            const SizedBox(height: Space.x3),
            const Callout(icon: AppIcons.disagree, body: S.checklistDisagrees),
          ],
          if (r.config == CaptureConfig.singleViewFrontal) ...[
            const SizedBox(height: Space.x3),
            const Callout(body: S.singleViewNote),
          ],
          if (less != null) ...[
            const SizedBox(height: Space.x5),
            Divider(color: p.border),
            const SizedBox(height: Space.x4),
            const SectionLabel(S.lessChecklist),
            const SizedBox(height: Space.x1 + 2),
            Text(
              S.lessScoreLine(less.score),
              style: TypeScale.bodyStrong.tabular.copyWith(color: p.textPrimary),
            ),
            if (less.isPartial)
              Text(
                S.lessMeasurableLine(less.measurableCount),
                style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
              ),
            const SizedBox(height: 2),
            Text(S.lessCutoffCitation, style: TypeScale.caption.copyWith(color: p.textSecondary)),
          ],
          const SizedBox(height: Space.x5),
          const _HowToRead(),
          const SizedBox(height: Space.x3),
          const Disclaimer(),
        ],
      ),
    );
  }
}

class _HowToRead extends StatefulWidget {
  const _HowToRead();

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
          curve: Motion.curve,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(Space.x3, Space.x2, Space.x3, 0),
                  child: Text(S.howToReadBody, style: TypeScale.small.copyWith(color: p.textSecondary)),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
