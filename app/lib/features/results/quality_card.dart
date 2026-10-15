import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';

class QualityCard extends StatelessWidget {
  const QualityCard({super.key, required this.result});

  final ScreeningResult result;

  @override
  Widget build(BuildContext context) {
    final q = result.quality;
    final confidence = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel(S.landmarkConfidence),
        const SizedBox(height: Space.x3),
        for (final g in JointGroup.values)
          _ConfidenceBar(label: S.jointGroup(g), value: q.groupConfidence[g] ?? 0),
      ],
    );
    final provenance = Wrap(
      spacing: Space.x8,
      runSpacing: Space.x5,
      children: [
        Stat(label: S.framesAnalysed, value: S.framesOf(q.framesAnalysed, q.framesTotal)),
        Stat(label: S.frameRate, value: q.fps.toStringAsFixed(0), unit: S.unitFps),
        Stat(label: S.processingTime, value: seconds(result.totalMs), unit: S.unitSeconds),
        Stat(label: S.captureLabel, value: S.captureName(result.config)),
        Stat(label: S.modelLabel, value: result.provenance.modelVersion),
        Stat(label: S.rulesLabel, value: result.provenance.rulesVersion),
        Stat(label: S.backendLabel, value: result.provenance.backend),
        Stat(
          label: S.poseDelegateLabel,
          value: S.poseDelegateShort(result.provenance),
          caption: S.poseDelegateCaption(result.provenance),
        ),
      ],
    );
    return AppCard(
      title: S.qualityTitle,
      trailing: OnDeviceBadge(label: S.processedOnDevice(seconds(result.totalMs))),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 900
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: confidence),
                  const SizedBox(width: Space.x10),
                  Expanded(flex: 2, child: provenance),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  confidence,
                  const SizedBox(height: Space.x6),
                  provenance,
                ],
              ),
      ),
    );
  }
}

/// One joint group's mean landmark confidence, with the gate marked.
class _ConfidenceBar extends StatelessWidget {
  const _ConfidenceBar({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final below = value < landmarkConfidenceGate;
    return Semantics(
      label: '$label ${(value * 100).round()}%${below ? ', ${S.belowGate}' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.x2 + 2),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              child: Text(label, style: TypeScale.small.copyWith(color: p.textPrimary)),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => SizedBox(
                  height: 8,
                  child: Stack(
                    children: [
                      Positioned.fill(child: ColoredBox(color: p.subtle)),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: c.maxWidth * value.clamp(0.0, 1.0),
                        child: ColoredBox(color: below ? p.textPrimary : p.markNeutral),
                      ),
                      Positioned(
                        left: c.maxWidth * landmarkConfidenceGate - 0.5,
                        top: -2,
                        bottom: -2,
                        width: 1,
                        child: ColoredBox(color: p.textPrimary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                '${(value * 100).round()}%',
                textAlign: TextAlign.right,
                style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
