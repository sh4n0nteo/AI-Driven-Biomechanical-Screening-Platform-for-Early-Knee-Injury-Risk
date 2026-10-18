/// The screening pipeline contract (M1-M6, timings for M9).
///
/// The UI depends only on this file. The mock pipeline and, later, the real
/// on-device pipeline (pose model in a Web Worker, ONNX Runtime Web) both
/// implement [ScreeningPipeline]; swapping one for the other is a provider
/// override and touches no screen.
library;

import 'capture.dart';
import 'screening_result.dart';

/// Stages in run order, matching the processing screen's stepper.
enum PipelineStage { validate, pose, events, kinematics, score, explain }

class StageTiming {
  const StageTiming(this.stage, this.ms);

  final PipelineStage stage;
  final int ms;
}

/// Everything a pipeline run reports. A stream (not a single Future) so the
/// processing screen can show live progress, and so results, export and the
/// runtime panel can all observe the same run.
sealed class PipelineEvent {
  const PipelineEvent();
}

class StageStarted extends PipelineEvent {
  const StageStarted(this.stage);

  final PipelineStage stage;
}

class StageProgress extends PipelineEvent {
  const StageProgress(this.stage, this.fraction);

  final PipelineStage stage;

  /// 0..1 within the stage.
  final double fraction;
}

class StageCompleted extends PipelineEvent {
  const StageCompleted(this.stage, this.ms);

  final PipelineStage stage;
  final int ms;
}

/// The run stopped at [stage].
///
/// A screening that cannot be assessed (landmarks below the confidence gate,
/// no landing found) still produces a [result] carrying the quality report,
/// so the UI can explain what failed and when. A system fault (decode error,
/// out of memory) has no result and an [error] instead.
class PipelineFailed extends PipelineEvent {
  const PipelineFailed(this.stage, {this.result, this.error});

  final PipelineStage stage;
  final ScreeningResult? result;
  final Object? error;
}

class PipelineCompleted extends PipelineEvent {
  const PipelineCompleted(this.result);

  final ScreeningResult result;
}

/// Validation failed before any processing. Carried as [PipelineFailed.error].
class InputValidationFailure {
  const InputValidationFailure(this.issues);

  final List<ValidationIssue> issues;
}

/// Runs one screening. Cancel by cancelling the stream subscription.
abstract interface class ScreeningPipeline {
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config);

  /// Shown in provenance and the runtime panel (e.g. "WebGPU", "mock").
  String get backendName;

  /// True while results are synthetic; drives the "Demo data" pill.
  bool get isDemo;

  /// Model build tag shown in the footer and provenance.
  String get modelVersion;
}
