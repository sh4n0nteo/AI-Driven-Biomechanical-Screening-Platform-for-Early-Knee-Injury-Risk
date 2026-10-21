import 'pose_run.dart';

class BrowserPoseEstimator {
  const BrowserPoseEstimator({
    required this.targetShortEdge,
    this.choice = const DelegateChoice(PoseDelegate.cpu),
  });

  final int targetShortEdge;
  final DelegateChoice choice;

  Future<PoseRun> run(Object clip, {void Function(int done, int total)? onProgress}) =>
      throw UnsupportedError('Pose estimation needs a browser.');
}
