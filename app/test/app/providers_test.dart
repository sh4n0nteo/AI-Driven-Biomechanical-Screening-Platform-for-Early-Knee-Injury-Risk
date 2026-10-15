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

  test('the delegate override is read before or inside the # part of the page address', () {
    expect(delegateOverrideFromUrl(Uri.parse('http://x/?delegate=cpu#/new')), 'cpu');
    expect(delegateOverrideFromUrl(Uri.parse('http://x/#/new?delegate=cpu')), 'cpu');
    expect(delegateOverrideFromUrl(Uri.parse('http://x/#/results/S001')), isNull);
  });

  test('the pipeline records the session delegate (GPU outside a browser: WebGL2 unknown)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(delegateChoiceProvider), const DelegateChoice.gpu());
  });
}
