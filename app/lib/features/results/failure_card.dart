import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/mock/fixtures.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../run/run_controller.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';

/// Why a trial could not be assessed, when it failed, and how to film it
/// again. Replaces the verdict card for unable-to-assess results.
class FailureCard extends ConsumerWidget {
  const FailureCard({super.key, required this.result, required this.controller});

  static const testKey = ValueKey('failure-card');

  final ScreeningResult result;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final q = result.quality;
    final reason = q.reasons.lastOrNull ?? QualityReasonCode.lowLandmarkConfidence;
    final noLanding =
        reason == QualityReasonCode.landingNotDetected || reason == QualityReasonCode.dropTooSmall;
    final spans = reason == QualityReasonCode.lowLandmarkConfidence;
    final (title, body, tips) = switch (reason) {
      QualityReasonCode.lowLandmarkConfidence => (S.failQualityTitle, S.failQualityBody, S.failQualityTips),
      QualityReasonCode.landingNotDetected => (S.failLandingTitle, S.failLandingBody, S.failLandingTips),
      QualityReasonCode.videoUnreadable => (S.failVideoTitle, S.failVideoBody, S.failVideoTips),
      QualityReasonCode.decodeFailed => (S.failDecodeTitle, S.failDecodeBody, S.failDecodeTips),
      QualityReasonCode.noPose => (S.failNoPoseTitle, S.failNoPoseBody, S.failNoPoseTips),
      QualityReasonCode.syncUnresolved => (
        S.failSyncTitle,
        q.code == 'LANDING_SYNC_NO_OVERLAP' ? S.failSyncOverlapBody : S.failSyncBody,
        S.failSyncTips,
      ),
      QualityReasonCode.degenerateGeometry => (S.failGeometryTitle, S.failGeometryBody, S.failGeometryTips),
      QualityReasonCode.dropTooSmall => (S.failDropTitle, S.failDropBody, S.failDropTips),
    };

    Widget numbered(List<String> lines) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, line) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Space.x2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: Space.x6,
                  child: Text(
                    (i + 1).toString().padLeft(2, '0'),
                    style: TypeScale.monoLabel.copyWith(color: p.textTertiary, height: 20 / 11),
                  ),
                ),
                Expanded(
                  child: Text(line, style: TypeScale.body.copyWith(color: p.textPrimary)),
                ),
              ],
            ),
          ),
      ],
    );

    void useDemo() {
      const trial = DemoTrial.a;
      ref.read(runControllerProvider.notifier).start(VideoInput.demo(trial.id), trial.config);
      context.go(Routes.processing);
    }

    return AppCard(
      key: testKey,
      title: S.resultsVerdict,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VerdictBadge(tone: toneOf(result.state), size: VerdictBadgeSize.large),
          const SizedBox(height: Space.x4),
          Semantics(
            header: true,
            child: Text(title, style: TypeScale.title.copyWith(color: p.textPrimary)),
          ),
          const SizedBox(height: Space.x2),
          Text(body, style: TypeScale.body.copyWith(color: p.textSecondary)),
          const SizedBox(height: Space.x5),
          Divider(color: p.border),
          const SizedBox(height: Space.x4),
          SectionLabel(noLanding ? S.failWhatChecked : S.failWhatFailed),
          const SizedBox(height: Space.x3),
          if (noLanding) numbered(S.failLandingChecks),
          if (spans)
            for (final span in q.spans) _SpanRow(span: span, fps: q.fps, controller: controller),
          if (q.code != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.x2),
              child: Text(
                S.failCode(q.code!, q.detail),
                key: const ValueKey('failure-code'),
                style: TypeScale.monoLabel.copyWith(color: p.textSecondary),
              ),
            ),
          const SizedBox(height: Space.x5),
          const SectionLabel(S.failHowToRecord),
          const SizedBox(height: Space.x3),
          numbered(tips),
          const SizedBox(height: Space.x6),
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x3,
            children: [
              AppButton.primary(
                label: S.tryAgain,
                leadingIcon: AppIcons.retry,
                onPressed: () => context.go(Routes.newScreening),
              ),
              AppButton(label: S.useDemoTrial, leadingIcon: AppIcons.film, onPressed: useDemo),
            ],
          ),
          const SizedBox(height: Space.x5),
          const Disclaimer(),
        ],
      ),
    );
  }
}

/// One joint group that stayed below the confidence gate: which, on which
/// camera, when, and how low. Selecting it shows the first failed frame.
class _SpanRow extends StatelessWidget {
  const _SpanRow({required this.span, required this.fps, required this.controller});

  final LowConfidenceSpan span;
  final double fps;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    String secs(int frame) => (frame / fps).toStringAsFixed(2);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.x3),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Wrap(
        spacing: Space.x4,
        runSpacing: Space.x2,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(AppIcons.lessNotMeasurable, size: 16, color: p.textPrimary),
              ),
              const SizedBox(width: Space.x2),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      S.failSpanTitle(S.jointGroup(span.group), S.cameraName(span.view)),
                      style: TypeScale.bodyStrong.copyWith(color: p.textPrimary),
                    ),
                    Text(
                      S.failSpanFrames(
                        span.startFrame + 1,
                        span.endFrame + 1,
                        secs(span.startFrame),
                        secs(span.endFrame),
                      ),
                      style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
                    ),
                    Text(
                      S.failSpanConfidence(
                        (span.minConfidence * 100).round(),
                        (landmarkConfidenceGate * 100).round(),
                      ),
                      style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppButton.ghost(
            label: S.failShowSpan(span.startFrame + 1),
            size: AppButtonSize.small,
            onPressed: () => controller
              ..pause()
              ..seek(span.startFrame),
          ),
        ],
      ),
    );
  }
}
