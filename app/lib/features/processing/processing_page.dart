import 'dart:async';
import 'dart:math' as math;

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
import '../results/curves_card.dart' show landingWindow;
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

  // The hand-off (D-033) is one clock: the landing strip draws over the hold,
  // then this screen leaves over Motion.base, and the result takes over at
  // 40% of that exit, so the two overlap rather than cut. Under reduced motion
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

  /// Pause on the finished stepper so the last step (and, when the run found
  /// a landing, its events and knee trace) is seen, then leave and hand over
  /// to the result, which reveals itself. Any click or key skips the pause.
  void _handOver(RunState run) {
    if (_target != null) return;
    final r = _target = run.result!;
    final completed = run.phase == RunPhase.completed;
    if (context.reduceMotion) {
      _still = Timer(completed ? _holdDone : _holdFailed, _go);
    } else {
      _hold = r.events != null ? _stripDraw : (completed ? _holdDone : _holdFailed);
      _handOff = AnimationController(vsync: this, duration: _hold + Motion.base)
        ..addListener(() {
          if (_handOff!.value >= _goAt) _go();
        })
        ..forward();
    }
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// Where on the hand-off clock the result takes over.
  double get _goAt => (_hold + Motion.base * routeHandover).inMicroseconds / (_hold + Motion.base).inMicroseconds;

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
    if (run?.result != null && (run!.phase == RunPhase.completed || run.phase == RunPhase.failed)) _handOver(run);

    if (run == null) {
      return ShellPage(
        child: EmptyState(
          icon: AppIcons.workflow,
          title: S.noRunTitle,
          body: S.noRunBody,
          action: AppButton.primary(label: S.startScreening, onPressed: () => context.go(Routes.newScreening)),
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
            height: 288,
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
          const SizedBox(height: Space.x3),
          SizedBox(
            height: 72,
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _LandingStripPainter(
                    result: _target?.events == null ? null : _target,
                    progress: _handOff == null
                        ? kAlwaysCompleteAnimation
                        : _handOff!.drive(
                            CurveTween(
                              curve: Interval(0, _stripDraw.inMicroseconds / _handOff!.duration!.inMicroseconds),
                            ),
                          ),
                    palette: p,
                  ),
                ),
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
        ? c.drive(CurveTween(curve: Interval(_hold.inMicroseconds / c.duration!.inMicroseconds, 1, curve: Motion.exit)))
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
              builder: (_, child) => Transform.translate(offset: Offset(-Space.x3 * exit.value, 0), child: child),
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

/// How long the landing strip takes to draw at the end of a run that found a
/// landing: the event markers drop over Motion.base while the landing window
/// widens over Motion.long, then the knee trace draws over Motion.long.
final Duration _stripDraw = Motion.base + Motion.long;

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
          builder: (_, child) => Transform.translate(offset: Offset(_x.value * (box.maxWidth - 2), 0), child: child),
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

/// The run's landing at a glance, drawn from the result's own numbers once
/// the run ends (D-033): a timeline of the whole clip where the IC and KFmax
/// markers drop in and the landing window widens between them, and below it
/// the knee-flexion trace over the landing phase, drawn left to right. Until
/// then, an empty track.
class _LandingStripPainter extends CustomPainter {
  _LandingStripPainter({required this.result, required this.progress, required this.palette})
    : super(repaint: progress);

  final ScreeningResult? result;
  final Animation<double> progress;
  final AppPalette palette;

  static const double _track = 18;
  static const double _traceTop = 30;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final w = size.width;
    canvas.drawRect(Rect.fromLTWH(0, _track - 1, w, 2), Paint()..color = p.border);
    final r = result;
    final e = r?.events;
    if (r == null || e == null) return;

    final total = _stripDraw.inMicroseconds.toDouble();
    double part(Duration from, Duration length, Curve curve) => Interval(
      from.inMicroseconds / total,
      (from + length).inMicroseconds / total,
      curve: curve,
    ).transform(progress.value);
    final markers = part(Duration.zero, Motion.base, Motion.standard);
    final band = part(Duration.zero, Motion.long, Motion.emphasized);
    final trace = part(Motion.base, Motion.long, Motion.emphasized);

    final k = r.kinematics;
    final n = k?.kneeFlexionLeft.length ?? r.pose.frontal.length;
    double x(int f) => n <= 1 ? 0 : f / (n - 1) * w;

    // Landing window: grows from IC toward KFmax.
    final ic = x(e.icFrame);
    canvas.drawRect(
      Rect.fromLTRB(ic, _track - 5, ic + (x(e.kfmaxFrame) - ic) * band, _track + 5),
      Paint()..color = p.borderStrong,
    );

    // Markers fall 12 px into place and fade in.
    final drop = (1 - markers) * Space.x3;
    for (final (f, label) in [(e.icFrame, S.markerIc), (e.kfmaxFrame, S.markerKfmax)]) {
      final c = p.textSecondary.withValues(alpha: markers);
      canvas.drawRect(Rect.fromLTWH(x(f) - 0.5, _track - 8 - drop, 1, 16), Paint()..color = c);
      final tp = TextPainter(
        text: TextSpan(
          text: label.toUpperCase(),
          style: TypeScale.monoLabel.copyWith(color: c),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(math.min(x(f) + 3, w - tp.width), -6 - drop));
    }

    if (k == null || trace <= 0) return;
    final (from, to) = landingWindow(e, n);
    final values = [
      for (var f = from; f <= to; f++) ...[k.kneeFlexionLeft[f], k.kneeFlexionRight[f]],
    ].where((v) => v.isFinite);
    if (values.isEmpty || to <= from) return;
    final lo = values.reduce(math.min);
    final hi = math.max(values.reduce(math.max), lo + 1);
    final plot = Rect.fromLTRB(0, _traceTop + 14, w, size.height);
    Offset at(int f, double v) =>
        Offset(plot.left + (f - from) / (to - from) * plot.width, plot.bottom - (v - lo) / (hi - lo) * plot.height);

    final label = TextPainter(
      text: TextSpan(
        text: S.curveKnee.toUpperCase(),
        style: TypeScale.monoLabel.copyWith(color: p.textSecondary.withValues(alpha: math.min(1, trace * 4))),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, const Offset(0, _traceTop));

    for (final (series, color) in [(k.kneeFlexionLeft, p.seriesLeft), (k.kneeFlexionRight, p.seriesRight)]) {
      final path = Path();
      var pen = false;
      for (var f = from; f <= to; f++) {
        final v = series[f];
        if (!v.isFinite) {
          pen = false;
          continue;
        }
        final o = at(f, v);
        pen ? path.lineTo(o.dx, o.dy) : path.moveTo(o.dx, o.dy);
        pen = true;
      }
      _drawOn(
        canvas,
        path,
        trace,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  /// Draws the first [t] of [path]'s length, in order across its contours,
  /// so a trace with gaps still draws left to right (PathMetric, not a clip:
  /// a clip reveals by x, so a steep stretch would pop in at once).
  static void _drawOn(Canvas canvas, Path path, double t, Paint paint) {
    final metrics = path.computeMetrics().toList();
    var budget = metrics.fold(0.0, (a, m) => a + m.length) * t;
    for (final m in metrics) {
      if (budget <= 0) break;
      canvas.drawPath(m.extractPath(0, math.min(budget, m.length)), paint);
      budget -= m.length;
    }
  }

  @override
  bool shouldRepaint(_LandingStripPainter old) =>
      old.result != result || old.progress != progress || old.palette != palette;
}
