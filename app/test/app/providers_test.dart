import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/pipeline/pose/pose_run.dart' show PoseFailure, PoseFailureReason;
import 'package:acl_screening/pipeline/real_pipeline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _upload = VideoInput(
  frontal: VideoClip(
    name: 'f.mp4',
    mimeType: 'video/mp4',
    sizeBytes: 1,
    view: CameraView.frontal,
    source: 'bytes',
  ),
);

void main() {
  test('the default pipeline is the one real pipeline, with the demo replay (D-039)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final p = container.read(pipelineProvider) as RealScreeningPipeline;
    expect(p.demoPose, isNotNull);
    expect(p.modelVersion, RealPipelineAssets.current.booster.modelVersion);
  });

  test('demo trials pose through the replay, recordings through the browser runner, never crossed', () async {
    final browser = <Object>[];
    final replay = <Object>[];
    PoseRunner recorder(List<Object> into) => (clip, choice, onProgress) async {
      into.add(clip);
      throw const PoseFailure(PoseFailureReason.noPose, 'recorded');
    };
    final p = RealScreeningPipeline(
      assets: RealPipelineAssets.current,
      delegate: const DelegateChoice(PoseDelegate.cpu),
      pose: recorder(browser),
      demoPose: recorder(replay),
    );
    await p.run(const VideoInput.demo('A'), CaptureConfig.twoView).toList();
    await p.run(_upload, CaptureConfig.singleViewFrontal).toList();
    expect(replay, ['A/frontal', 'A/lateral']);
    expect(browser, ['bytes']);
    // The replay refuses anything that is not a demo clip.
    final run = demoPoseRunner(DemoLibrary((_) async => '{}'), delay: (_) async {});
    await expectLater(run('bytes', const DelegateChoice(PoseDelegate.cpu), (_, _) {}), throwsArgumentError);
    await expectLater(
      run('Z/frontal', const DelegateChoice(PoseDelegate.cpu), (_, _) {}),
      throwsArgumentError,
    );
    await expectLater(
      run('B/lateral', const DelegateChoice(PoseDelegate.cpu), (_, _) {}),
      throwsArgumentError,
    );
  });

  test('a pipeline without the replay refuses demo input', () {
    final p = RealScreeningPipeline(
      assets: RealPipelineAssets.current,
      delegate: const DelegateChoice(PoseDelegate.cpu),
    );
    expect(() => p.run(const VideoInput.demo('A'), CaptureConfig.twoView).toList(), throwsArgumentError);
  });

  test('the delegate override is read before or inside the # part of the page address', () {
    expect(delegateOverrideFromUrl(Uri.parse('http://x/?delegate=cpu#/new')), 'cpu');
    expect(delegateOverrideFromUrl(Uri.parse('http://x/#/new?delegate=cpu')), 'cpu');
    expect(delegateOverrideFromUrl(Uri.parse('http://x/#/results/S001')), isNull);
  });

  test('the pipeline records the session delegate (CPU by default, D-032)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(delegateChoiceProvider), const DelegateChoice(PoseDelegate.cpu));
  });
}
