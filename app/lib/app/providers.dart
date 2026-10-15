import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mock/mock_screening_pipeline.dart';
import '../domain/domain.dart';
import '../features/runtime/runtime_probe.dart';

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

/// THE swap point between the mock and the real on-device pipeline.
///
/// Every screen reads the pipeline through this provider and nothing else.
/// To switch to the real implementation, change the one line below to return
/// it (or override this provider in main.dart's ProviderScope). No screen
/// changes; the "Demo data" pill disappears because it reads [isDemo].
final pipelineProvider = Provider<ScreeningPipeline>(
  (ref) => MockScreeningPipeline(delegate: ref.watch(delegateChoiceProvider)),
);
