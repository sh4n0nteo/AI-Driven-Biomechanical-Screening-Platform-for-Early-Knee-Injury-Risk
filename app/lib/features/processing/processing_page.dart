import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../capture/capture_setup.dart';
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

class _ProcessingPageState extends ConsumerState<ProcessingPage> with SingleTickerProviderStateMixin {
  Timer? _clock;

  // The hand-off (D-033) is one clock: the finished stepper holds, then this
  // screen leaves over Motion.base, and the result takes over at 40% of that
  // exit, so the two overlap rather than cut. Under reduced motion
  // a timer holds the finished stepper instead and nothing moves.
  AnimationController? _handOff;
  Timer? _still;
  ScreeningResult? _target;
  Duration _hold = Duration.zero;
  bool _went = false;

  @override
  void dispose() {
    _handOff?.dispose();
    _still?.cancel();
    _clock?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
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

  /// Pause on the finished stepper so the last step is seen, then leave and
  /// hand over to the result, which reveals itself. Any click or key skips
  /// the pause.
  void _handOver(RunState run) {
    if (_target != null) return;
    _target = run.result!;
    final completed = run.phase == RunPhase.completed;
    if (context.reduceMotion) {
      _still = Timer(completed ? _holdDone : _holdFailed, _go);
    } else {
      _hold = completed ? _holdDone : _holdFailed;
      _handOff = AnimationController(vsync: this, duration: _hold + Motion.base)
        ..addListener(() {
          if (_handOff!.value >= _goAt) _go();
        })
        ..forward();
    }
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// Where on the hand-off clock the result takes over.
  double get _goAt =>
      (_hold + Motion.base * routeHandover).inMicroseconds / (_hold + Motion.base).inMicroseconds;

  void _go() {
    if (_went || !mounted) return;
    _went = true;
    HardwareKeyboard.instance.removeHandler(_onKey);
    context.go(Routes.resultsFor(_target!.id), extra: Routes.fromRun);
  }

  /// Jumps the hold to its end: the result takes over now and this screen
  /// finishes leaving under it.
  void _skip() {
    final c = _handOff;
    if (c != null && c.value < _goAt) {
      c
        ..value = _goAt
        ..forward();
    } else if (_still != null) {
      _still!.cancel();
      _go();
    }
  }

  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent) _skip();
    return false;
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
        case RunPhase.completed || RunPhase.failed when result != null:
          _handOver(next);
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
    if (run?.result != null && (run!.phase == RunPhase.completed || run.phase == RunPhase.failed)) {
      _handOver(run);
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

    // A demo trial shows its own synthetic skeleton; a recording shows its
    // first frame, because the pipeline streams no landmarks to the UI yet
    // (D-033). The sweep runs only while pose is being detected.
    final poseActive = run.stages[PipelineStage.pose]!.status == StepStatus.active;
    final firstFrame = run.input.isDemo ? null : ref.read(captureSetupProvider).frontal?.firstFrame;
    final preview = AppCard(
      title: S.processingPreview,
      subtitle: run.input.isDemo ? S.processingPreviewNote : S.runtimeDataReal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 360,
            child: ExcludeSemantics(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (run.input.isDemo)
                    _DemoSkeleton(
                      trial: DemoTrial.byId(run.input.demoTrialId) ?? DemoTrial.a,
                      pose: run.stages[PipelineStage.pose]!,
                    )
                  else if (firstFrame != null)
                    _FirstFrame(bytes: firstFrame),
                  if (poseActive && !context.reduceMotion) const _ScanSweep(),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    // This screen owns its exits (the router leaves it alone, D-033): the
    // hand-off clock's last Motion.base, or else the route's own fade-through.
    final c = _handOff;
    final exit = c != null
        ? c.drive(
            CurveTween(
              curve: Interval(_hold.inMicroseconds / c.duration!.inMicroseconds, 1, curve: Motion.exit),
            ),
          )
        : (_went ? kAlwaysCompleteAnimation : kAlwaysDismissedAnimation);
    final routeLeave = ModalRoute.of(context)?.secondaryAnimation;
    final leave = _went || routeLeave == null || context.reduceMotion
        ? kAlwaysDismissedAnimation
        : routeLeave.drive(CurveTween(curve: const Interval(0, routeHandover, curve: Motion.exit)));

    final wide = MediaQuery.sizeOf(context).width >= Layout.compact;
    return ShellPage(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _skip(),
        child: FadeTransition(
          opacity: ReverseAnimation(leave),
          child: FadeTransition(
            opacity: ReverseAnimation(exit),
            child: AnimatedBuilder(
              animation: exit,
              // Leaves in the direction of the flow: toward the result.
              builder: (_, child) =>
                  Transform.translate(offset: Offset(-Space.x3 * exit.value, 0), child: child),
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
          ),
        ),
      ),
    );
  }
}

/// A demo trial's synthetic skeleton, at the frame the pose stage's reported
/// progress has reached: it moves only while that stage advances (D-033).
class _DemoSkeleton extends StatelessWidget {
  const _DemoSkeleton({required this.trial, required this.pose});

  final DemoTrial trial;
  final StageState pose;

  static final _sequences = <DemoTrial, LandmarkSequence>{};

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final seq = _sequences.putIfAbsent(trial, () => generateDvj(trial.params).pose.frontal);
    final at = switch (pose.status) {
      StepStatus.pending => 0.0,
      StepStatus.done => 1.0,
      _ => pose.fraction,
    };
    // Glides between progress reports so the skeleton moves, never jumps.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: at),
      duration: context.motion(Motion.base),
      builder: (_, t, _) => ClipRect(
        child: CustomPaint(
          painter: SkeletonPainter(
            sequence: seq,
            frame: (t * (seq.length - 1)).round(),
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

/// The recording's first frame, decoded at upload and held in memory only.
/// Fades in once.
class _FirstFrame extends StatelessWidget {
  const _FirstFrame({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: context.motion(Motion.slow),
    curve: Motion.standard,
    builder: (_, t, child) => Opacity(opacity: t, child: child),
    child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true),
  );
}

/// A thin accent line sweeping left to right, one pass per Motion.base. The
/// only ongoing motion in the app (D-033): it exists only while pose is being
/// detected and is removed, with its ticker, the moment that stage ends.
class _ScanSweep extends StatefulWidget {
  const _ScanSweep();

  @override
  State<_ScanSweep> createState() => _ScanSweepState();
}

class _ScanSweepState extends State<_ScanSweep> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.base)..repeat();
  late final Animation<double> _x = _c.drive(CurveTween(curve: Motion.sweep));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (_, box) => AnimatedBuilder(
          animation: _x,
          builder: (_, child) =>
              Transform.translate(offset: Offset(_x.value * (box.maxWidth - 2), 0), child: child),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 2,
              height: box.maxHeight,
              child: ColoredBox(color: p.accentText),
            ),
          ),
        ),
      ),
    );
  }
}
