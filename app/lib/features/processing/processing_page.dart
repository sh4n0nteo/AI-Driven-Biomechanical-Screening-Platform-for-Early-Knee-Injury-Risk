import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/shell.dart';
import '../../data/mock/fixtures.dart';
import '../../data/mock/synthetic_dvj.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../pipeline/real_pipeline.dart' show PipelineFault;
import '../../l10n/strings.dart';
import '../run/run_controller.dart';
import '../shared/skeleton_painter.dart';
import 'run_time.dart';

/// How long the finished stepper stays up before the result shows: long
/// enough to see the last step tick, longer on failure so the failed step and
/// its reason can be read.
const Duration _holdDone = Motion.slow;
final Duration _holdFailed = Motion.slow * 2;

String _stageTitle(PipelineStage s) => switch (s) {
  PipelineStage.validate => S.stageValidate,
  PipelineStage.pose => S.stagePose,
  PipelineStage.events => S.stageEvents,
  PipelineStage.kinematics => S.stageKinematics,
  PipelineStage.score => S.stageScore,
  PipelineStage.explain => S.stageExplain,
};

class ProcessingPage extends ConsumerStatefulWidget {
  const ProcessingPage({super.key});

  @override
  ConsumerState<ProcessingPage> createState() => _ProcessingPageState();
}

class _ProcessingPageState extends ConsumerState<ProcessingPage> {
  Timer? _fade;
  Timer? _leave;
  Timer? _clock;
  bool _leaving = false;

  @override
  void dispose() {
    _fade?.cancel();
    _leave?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  /// Ticks the elapsed time once a second while a real run is running.
  void _syncClock(RunState? run) {
    final ticking = run != null && !run.input.isDemo && run.phase == RunPhase.running;
    if (ticking && _clock == null) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!ticking) {
      _clock?.cancel();
      _clock = null;
    }
  }

  /// "About 25 s for two clips on this device · Elapsed 12 s": frames × the ms/frame this
  /// run has measured so far (D-032). Real runs only: a demo trial runs no pose model.
  String? _timeLine(RunState run) {
    if (run.input.isDemo) return null;
    final now = DateTime.now();
    final pose = run.stages[PipelineStage.pose]!;
    final since = pose.since;
    final expected = since == null
        ? null
        : expectedRunTime(
            beforePose: since.difference(run.startedAt),
            poseElapsed: now.difference(since),
            poseFraction: pose.fraction,
            poseMs: pose.status == StepStatus.done ? pose.ms : null,
          );
    final clips = run.config == CaptureConfig.twoView ? 2 : 1;
    return '${expected == null ? S.measuringSpeed : S.expectedTime(roundedSeconds(expected), clips)}'
        ' · ${S.elapsedTime(now.difference(run.startedAt).inSeconds)}';
  }

  /// Pause on the finished stepper so the last step is seen, fade this screen
  /// out over the end of that pause, then hand over to the result, which
  /// reveals itself (the route adds no transition, so nothing stacks).
  void _goToResult(ScreeningResult r, Duration after) {
    _fade?.cancel();
    _leave?.cancel();
    _fade = Timer(after - context.motion(Motion.base), () {
      if (mounted) setState(() => _leaving = true);
    });
    _leave = Timer(after, () {
      if (mounted) context.go(Routes.resultsFor(r.id), extra: Routes.fromRun);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final run = ref.watch(runControllerProvider);
    _syncClock(run);

    ref.listen(runControllerProvider, (prev, next) {
      if (next == null || prev?.phase == next.phase) return;
      final result = next.result;
      switch (next.phase) {
        case RunPhase.completed when result != null:
          _goToResult(result, _holdDone);
        case RunPhase.failed when result != null:
          _goToResult(result, _holdFailed);
        case RunPhase.cancelled:
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) context.go(Routes.newScreening);
          });
        default:
          break;
      }
    });

    // A fast run can finish before this page first builds, so the listener
    // above never sees the transition. Move on to the result anyway.
    final done = run?.result;
    if (done != null &&
        _leave == null &&
        (run!.phase == RunPhase.completed || run.phase == RunPhase.failed)) {
      _goToResult(done, run.phase == RunPhase.completed ? _holdDone : _holdFailed);
    }

    if (run == null) {
      return ShellPage(
        child: EmptyState(
          icon: AppIcons.workflow,
          title: S.noRunTitle,
          body: S.noRunBody,
          action: AppButton.primary(
            label: S.startScreening,
            onPressed: () => context.go(Routes.newScreening),
          ),
        ),
      );
    }

    String? detailFor(PipelineStage stage) {
      if (run.failedStage != stage) return null;
      final reasons = run.result?.quality.reasons ?? const [];
      if (reasons.contains(QualityReasonCode.dropTooSmall)) return S.failDropTitle;
      if (reasons.contains(QualityReasonCode.landingNotDetected)) return S.stageFailedLanding;
      if (reasons.contains(QualityReasonCode.lowLandmarkConfidence)) return S.stageFailedQuality;
      return null;
    }

    final steps = [
      for (final stage in PipelineStage.values)
        StepData(
          title: _stageTitle(stage),
          status: run.stages[stage]!.status,
          progress: run.stages[stage]!.fraction,
          elapsedMs: run.stages[stage]!.ms,
          detail: detailFor(stage),
        ),
    ];

    final error = run.error;
    final timeLine = _timeLine(run);
    final stepperCard = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppStepper(steps: steps),
          const SizedBox(height: Space.x5),
          Divider(color: p.border),
          const SizedBox(height: Space.x4),
          if (error != null)
            Callout(
              tone: CalloutTone.systemError,
              title: S.runFailedTitle,
              body: error is InputValidationFailure
                  ? '${S.runFailedValidation} ${error.issues.map((i) => S.validationMessage(i.code)).join(' ')}'
                  : error is PipelineFault
                  ? '${S.runFailedSystem} ${S.failCode(error.code, error.detail)}'
                  : S.runFailedSystem,
              actions: [
                AppButton(
                  label: S.tryAgain,
                  leadingIcon: AppIcons.retry,
                  size: AppButtonSize.small,
                  onPressed: () => context.go(Routes.newScreening),
                ),
              ],
            )
          else ...[
            if (timeLine != null) ...[
              Row(
                children: [
                  Icon(AppIcons.timer, size: 16, color: p.textSecondary),
                  const SizedBox(width: Space.x2),
                  Expanded(
                    child: Text(
                      timeLine,
                      key: const Key('processing-time'),
                      style: TypeScale.small.copyWith(color: p.textSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.x3),
            ],
            Row(
              children: [
                Icon(AppIcons.cpu, size: 16, color: p.textSecondary),
                const SizedBox(width: Space.x2),
                Expanded(
                  child: Text(S.runningOnDevice, style: TypeScale.small.copyWith(color: p.textSecondary)),
                ),
                if (run.phase == RunPhase.running)
                  AppButton.ghost(
                    label: S.cancelScreening,
                    size: AppButtonSize.small,
                    onPressed: () => ref.read(runControllerProvider.notifier).cancel(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    final preview = AppCard(
      title: S.processingPreview,
      subtitle: S.processingPreviewNote,
      child: const SizedBox(height: 360, child: _PosePreview()),
    );

    final wide = MediaQuery.sizeOf(context).width >= Layout.compact;
    return ShellPage(
      child: AnimatedOpacity(
        opacity: _leaving ? 0 : 1,
        duration: context.motion(Motion.base),
        curve: Motion.exit,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(S.processingTitle, style: TypeScale.h1.copyWith(color: p.textPrimary)),
            const SizedBox(height: Space.x1),
            Text(S.processingSubtitle, style: TypeScale.body.copyWith(color: p.textSecondary)),
            const SizedBox(height: Space.x8),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: stepperCard),
                  const SizedBox(width: Space.x6),
                  Expanded(flex: 2, child: preview),
                ],
              )
            else ...[
              stepperCard,
              const SizedBox(height: Space.x4),
              preview,
            ],
          ],
        ),
      ),
    );
  }
}

/// A looping skeleton while the pipeline runs. Static under reduced motion.
class _PosePreview extends StatefulWidget {
  const _PosePreview();

  // Generated once and shared; it is the same synthetic movement as trial A.
  static final LandmarkSequence _sequence = generateDvj(DemoTrial.a.params).pose.frontal;

  @override
  State<_PosePreview> createState() => _PosePreviewState();
}

class _PosePreviewState extends State<_PosePreview> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  int _frame = 50;

  void _tick(Duration elapsed) {
    final seq = _PosePreview._sequence;
    final next = (elapsed.inMicroseconds * seq.fps / 1e6).floor() % seq.length;
    if (next != _frame) setState(() => _frame = next);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      unawaited(_ticker.start());
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: ClipRect(
        child: CustomPaint(
          painter: SkeletonPainter(
            sequence: _PosePreview._sequence,
            frame: _frame,
            left: p.textPrimary,
            right: p.markNeutral,
            floor: p.borderStrong,
            lowConfidence: p.textTertiary,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}
