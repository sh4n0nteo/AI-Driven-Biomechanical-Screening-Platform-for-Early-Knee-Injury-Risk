import 'pose_run.dart';

class BrowserPoseEstimator {
  const BrowserPoseEstimator({required this.targetShortEdge, this.delegate = PoseDelegate.cpu});

  final int targetShortEdge;
  final PoseDelegate delegate;

  Future<PoseRun> run(Object clip, {void Function(int done, int total)? onProgress}) =>
      throw UnsupportedError('Pose estimation needs a browser.');
}
