import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/session.dart';
import '../../design_system/components/stepper.dart';
import '../../domain/domain.dart';
import 'e2e_hook.dart';

enum RunPhase { running, completed, failed, cancelled }

class StageState {
  const StageState({this.status = StepStatus.pending, this.fraction = 0, this.ms, this.since});

  final StepStatus status;
  final double fraction;
  final int? ms;

  /// When the stage started (for the expected time, D-032).
  final DateTime? since;

  StageState copyWith({StepStatus? status, double? fraction, int? ms, DateTime? since}) => StageState(
    status: status ?? this.status,
    fraction: fraction ?? this.fraction,
    ms: ms ?? this.ms,
    since: since ?? this.since,
  );
}

/// Live state of the current screening run, built from the pipeline's events.
class RunState {
  const RunState({
    required this.input,
    required this.config,
    required this.phase,
    required this.stages,
    required this.startedAt,
    this.failedStage,
    this.result,
    this.error,
  });

  final VideoInput input;
  final CaptureConfig config;
  final RunPhase phase;
  final Map<PipelineStage, StageState> stages;
  final DateTime startedAt;
  final PipelineStage? failedStage;

  /// Set when the run completed, or failed with an unassessable result.
  final ScreeningResult? result;

  /// Set for system faults and validation failures.
  final Object? error;

  RunState copyWith({
    RunPhase? phase,
    Map<PipelineStage, StageState>? stages,
    PipelineStage? failedStage,
    ScreeningResult? result,
    Object? error,
  }) => RunState(
    input: input,
    config: config,
    phase: phase ?? this.phase,
    stages: stages ?? this.stages,
    startedAt: startedAt,
    failedStage: failedStage ?? this.failedStage,
    result: result ?? this.result,
    error: error ?? this.error,
  );
}

/// Starts runs, folds pipeline events into [RunState], and files finished
/// results into the session. The only place the UI talks to the pipeline.
class RunController extends Notifier<RunState?> {
  StreamSubscription<PipelineEvent>? _sub;

  @override
  RunState? build() {
    ref.onDispose(() => _sub?.cancel());
    return null;
  }

  void start(VideoInput input, CaptureConfig config) {
    unawaited(_sub?.cancel());
    state = RunState(
      input: input,
      config: config,
      phase: RunPhase.running,
      stages: {for (final s in PipelineStage.values) s: const StageState()},
      startedAt: DateTime.now(),
    );
    _sub = ref.read(pipelineProvider).run(input, config).listen(_on, onError: _onError);
  }

  void cancel() {
    unawaited(_sub?.cancel());
    _sub = null;
    final s = state;
    if (s != null && s.phase == RunPhase.running) state = s.copyWith(phase: RunPhase.cancelled);
  }

  void _update(PipelineStage stage, StageState Function(StageState) f) {
    final s = state!;
    state = s.copyWith(stages: {...s.stages, stage: f(s.stages[stage]!)});
  }

  void _on(PipelineEvent e) {
    if (state == null) return;
    _fold(e);
    // Test builds only (D-027 8); a false constant in the release build.
    if (e2eHook && e is! StageProgress) publishE2e(state!);
  }

  void _fold(PipelineEvent e) {
    switch (e) {
      case StageStarted(:final stage):
        _update(stage, (st) => st.copyWith(status: StepStatus.active, fraction: 0, since: DateTime.now()));
      case StageProgress(:final stage, :final fraction):
        _update(stage, (st) => st.copyWith(fraction: fraction));
      case StageCompleted(:final stage, :final ms):
        _update(stage, (st) => st.copyWith(status: StepStatus.done, fraction: 1, ms: ms));
      case PipelineFailed(:final stage, :final result, :final error):
        _update(stage, (st) => st.copyWith(status: StepStatus.failed));
        if (result != null) ref.read(sessionProvider.notifier).add(result);
        state = state!.copyWith(phase: RunPhase.failed, failedStage: stage, result: result, error: error);
      case PipelineCompleted(:final result):
        ref.read(sessionProvider.notifier).add(result);
        state = state!.copyWith(phase: RunPhase.completed, result: result);
    }
  }

  void _onError(Object error) {
    final s = state;
    if (s == null) return;
    final stage = s.stages.entries.where((e) => e.value.status == StepStatus.active).firstOrNull?.key;
    if (stage != null) _update(stage, (st) => st.copyWith(status: StepStatus.failed));
    state = state!.copyWith(phase: RunPhase.failed, failedStage: stage, error: error);
    if (e2eHook) publishE2e(state!);
  }
}

final runControllerProvider = NotifierProvider<RunController, RunState?>(RunController.new);
