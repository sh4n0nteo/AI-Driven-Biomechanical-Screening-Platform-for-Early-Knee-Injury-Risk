import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/pipeline/real_pipeline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recorder implements ScreeningPipeline {
  _Recorder(this.name);

  final String name;
  final runs = <VideoInput>[];

  @override
  String get backendName => name;

  @override
  bool get isDemo => false;

  @override
  String get modelVersion => name;

  @override
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config) {
    runs.add(input);
    return const Stream.empty();
  }
}

const _upload = VideoInput(
  frontal: VideoClip(name: 'f.mp4', mimeType: 'video/mp4', sizeBytes: 1, view: CameraView.frontal),
);

void main() {
  test('the default pipeline routes recordings to the real pipeline (D-027 1)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final p = container.read(pipelineProvider) as CompositeScreeningPipeline;
    expect(p.real, isA<RealScreeningPipeline>());
    expect(p.modelVersion, RealPipelineAssets.current.booster.modelVersion);
  });

  test('the composite sends demo trials to the mock and everything else to the real pipeline', () {
    final real = _Recorder('real');
    final demo = _Recorder('demo');
    final p = CompositeScreeningPipeline(real: real, demo: demo);
    p.run(const VideoInput.demo('A'), CaptureConfig.twoView);
    p.run(_upload, CaptureConfig.singleViewFrontal);
    expect(demo.runs.map((i) => i.demoTrialId), ['A']);
    expect(real.runs, [_upload]);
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
