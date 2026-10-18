import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mock/mock_screening_pipeline.dart';
import '../domain/domain.dart';
import '../features/runtime/runtime_probe.dart';
import '../pipeline/real_pipeline.dart';

/// The `delegate` parameter of the page URL, before or inside the `#` part
/// (`/?delegate=cpu#/new` or `/#/new?delegate=cpu`), read once at start-up.
String? delegateOverrideFromUrl([Uri? url]) {
  final u = url ?? Uri.base;
  return u.queryParameters['delegate'] ?? Uri.tryParse(u.fragment)?.queryParameters['delegate'];
}

/// The pose delegate for this session (D-020 addendum): GPU unless the browser
/// has no WebGL2 or the URL asks for CPU. Demo runs record it and use its range.
final delegateChoiceProvider = Provider<DelegateChoice>(
  (ref) =>
      chooseDelegate(webgl2Available: readRuntime().webgl2Available, override: delegateOverrideFromUrl()),
);

/// Built-in demo trials go to the mock, every recording to the real pipeline
/// (D-027 1). The mock refuses a recording, so nothing falls back to it.
class CompositeScreeningPipeline implements ScreeningPipeline {
  const CompositeScreeningPipeline({required this.real, required this.demo});

  final ScreeningPipeline real;
  final ScreeningPipeline demo;

  @override
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config) =>
      (input.isDemo ? demo : real).run(input, config);

  @override
  String get backendName => real.backendName;

  /// Per run since D-027: read [Provenance.isDemo] of the run or result.
  @override
  bool get isDemo => false;

  @override
  String get modelVersion => real.modelVersion;
}

/// THE swap point: every screen reads the pipeline through this provider and
/// nothing else. Tests override it with a single pipeline.
final pipelineProvider = Provider<ScreeningPipeline>((ref) {
  final delegate = ref.watch(delegateChoiceProvider);
  return CompositeScreeningPipeline(
    real: RealScreeningPipeline(assets: RealPipelineAssets.current, delegate: delegate),
    demo: MockScreeningPipeline(delegate: delegate),
  );
});
