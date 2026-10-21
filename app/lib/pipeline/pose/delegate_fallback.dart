import 'pose_run.dart';

/// Starts the landmarker on [choice]'s delegate (GPU only when asked for,
/// D-032). If the GPU landmarker fails to start, starts it on WASM-CPU
/// instead and returns the CPU choice with [DelegateFallback.gpuInitFailed],
/// so the run is labelled, and its range selected, by what actually ran.
/// [start] must leave nothing running when it throws.
Future<DelegateChoice> startWithFallback(
  DelegateChoice choice,
  Future<void> Function(PoseDelegate delegate) start,
) async {
  if (choice.delegate == PoseDelegate.cpu) {
    await start(PoseDelegate.cpu);
    return choice;
  }
  try {
    await start(PoseDelegate.gpu);
    return choice;
  } on PoseFailure catch (f) {
    if (f.reason != PoseFailureReason.modelLoad && f.reason != PoseFailureReason.workerError) rethrow;
    await start(PoseDelegate.cpu);
    return const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.gpuInitFailed);
  }
}
