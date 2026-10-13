import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RealPipeline implements ScreeningPipeline {
  @override
  String get backendName => 'test';

  @override
  bool get isDemo => false;

  @override
  String get modelVersion => 'test';

  @override
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config) => const Stream.empty();
}

void main() {
  test('the default pipeline is the mock, flagged as demo data', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(pipelineProvider).isDemo, isTrue);
  });

  test('a real pipeline swaps in with a single override', () {
    final container = ProviderContainer(overrides: [pipelineProvider.overrideWithValue(_RealPipeline())]);
    addTearDown(container.dispose);
    expect(container.read(pipelineProvider).isDemo, isFalse);
  });
}
