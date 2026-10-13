import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mock/mock_screening_pipeline.dart';
import '../domain/domain.dart';

/// THE swap point between the mock and the real on-device pipeline.
///
/// Every screen reads the pipeline through this provider and nothing else.
/// To switch to the real implementation, change the one line below to return
/// it (or override this provider in main.dart's ProviderScope). No screen
/// changes; the "Demo data" pill disappears because it reads [isDemo].
final pipelineProvider = Provider<ScreeningPipeline>((ref) => MockScreeningPipeline());
