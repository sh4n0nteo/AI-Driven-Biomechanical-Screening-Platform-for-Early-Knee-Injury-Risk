/// Which MediaPipe inference backend runs pose (D-019; D-026 c as applied in
/// D-032): WASM-CPU by default, GPU only when the page address asks for it,
/// falling back to CPU where WebGL2 is unavailable or GPU initialisation fails.
/// The delegate that ran selects the range the result shows, because each was
/// evaluated separately.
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

/// Why CPU ran when GPU was asked for.
enum DelegateFallback {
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

/// The delegate to try first: CPU, unless [override] (the page URL's
/// `delegate` parameter) asks for GPU. [webgl2Available] is null when unknown
/// (the GPU start-up then decides). Asking for GPU never forces it where
/// WebGL2 is missing.
DelegateChoice chooseDelegate({required bool? webgl2Available, String? override}) {
  if (override?.toLowerCase() != PoseDelegate.gpu.key) return const DelegateChoice(PoseDelegate.cpu);
  if (webgl2Available == false) {
    return const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.webgl2Unavailable);
  }
  return const DelegateChoice.gpu();
}
