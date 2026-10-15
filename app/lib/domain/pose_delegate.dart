/// Which MediaPipe inference backend runs pose (D-019, D-020 addendum): GPU
/// by default, WASM-CPU where WebGL2 is unavailable, GPU initialisation
/// fails, or CPU is asked for. The delegate that ran selects the range the
/// result shows, because each was evaluated separately.
library;

enum PoseDelegate {
  gpu('GPU'),
  cpu('CPU');

  const PoseDelegate(this.wire);

  /// The value tasks-vision expects in `baseOptions.delegate`, and the JSON key
  /// in lower case.
  final String wire;

  String get key => wire.toLowerCase();
}

/// Why the CPU fallback was used instead of the default GPU delegate.
enum DelegateFallback {
  /// `?delegate=cpu` in the page URL (for checks and screenshots).
  requested,

  /// The browser offers no WebGL2 to a worker.
  webgl2Unavailable,

  /// The GPU landmarker failed to start.
  gpuInitFailed,
}

/// The delegate a run uses, and the reason when it is the fallback.
class DelegateChoice {
  const DelegateChoice(this.delegate, {this.fallback});

  const DelegateChoice.gpu() : this(PoseDelegate.gpu);

  final PoseDelegate delegate;
  final DelegateFallback? fallback;

  @override
  bool operator ==(Object other) =>
      other is DelegateChoice && other.delegate == delegate && other.fallback == fallback;

  @override
  int get hashCode => Object.hash(delegate, fallback);
}

/// The delegate to try first. [webgl2Available] is null when unknown (the
/// GPU start-up then decides); [override] is the page URL's `delegate`
/// parameter. Asking for GPU never forces it where WebGL2 is missing.
DelegateChoice chooseDelegate({required bool? webgl2Available, String? override}) {
  if (override?.toLowerCase() == PoseDelegate.cpu.key) {
    return const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.requested);
  }
  if (webgl2Available == false) {
    return const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.webgl2Unavailable);
  }
  return const DelegateChoice.gpu();
}
