import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/domain.dart';
import '../features/runtime/runtime_probe.dart';
import '../pipeline/real_pipeline.dart';

/// The `delegate` parameter of the page URL, before or inside the `#` part
/// (`/?delegate=cpu#/new` or `/#/new?delegate=cpu`), read once at start-up.
String? delegateOverrideFromUrl([Uri? url]) {
  final u = url ?? Uri.base;
  return u.queryParameters['delegate'] ?? Uri.tryParse(u.fragment)?.queryParameters['delegate'];
}

/// The pose delegate for this session (D-032): CPU unless the URL asks for GPU
/// and the browser has WebGL2. Demo runs record it and use its range.
final delegateChoiceProvider = Provider<DelegateChoice>(
  (ref) =>
      chooseDelegate(webgl2Available: readRuntime().webgl2Available, override: delegateOverrideFromUrl()),
);

/// The built-in demo trials' synthetic landmarks (D-039), read from the
/// bundle once each. Tests read them from disk.
final demoLibraryProvider = Provider<DemoLibrary>((ref) => DemoLibrary(rootBundle.loadString));

/// A demo trial's frontal landmarks, for the processing preview.
final demoPreviewProvider = FutureProvider.family<LandmarkSequence, DemoTrial>(
  (ref, trial) async => landmarkSequenceOf(
    await ref.watch(demoLibraryProvider).run(trial, 'frontal', ref.watch(delegateChoiceProvider)),
  ),
);

/// THE swap point: every screen reads the pipeline through this provider and
/// nothing else. One pipeline for recordings and demo trials (D-039); tests
/// override it.
final pipelineProvider = Provider<ScreeningPipeline>(
  (ref) => RealScreeningPipeline(
    assets: RealPipelineAssets.current,
    delegate: ref.watch(delegateChoiceProvider),
    demoPose: demoPoseRunner(ref.watch(demoLibraryProvider)),
  ),
);
