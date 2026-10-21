/// The processing screen's expected time (D-032): measured on this device during this run,
/// never a figure from another machine.
library;

/// Expected time for the whole run: the time before pose, plus every frame to pose at the
/// ms/frame measured so far. Pose progress is frames done / frames to do, so that is
/// poseElapsed / poseFraction. Null until the measurement means something (5 % of the
/// frames and one second of pose); exact once pose has finished ([poseMs]). The stages
/// after pose take well under a second and are not added.
Duration? expectedRunTime({
  required Duration beforePose,
  required Duration poseElapsed,
  required double poseFraction,
  int? poseMs,
}) {
  if (poseMs != null) return beforePose + Duration(milliseconds: poseMs);
  if (poseFraction < 0.05 || poseElapsed < const Duration(seconds: 1)) return null;
  return beforePose + poseElapsed * (1 / poseFraction);
}

/// Whole seconds for the line: up to the next 5 s from 10 s on, so it never promises a
/// precision the measurement doesn't have.
int roundedSeconds(Duration d) {
  final s = (d.inMilliseconds / 1000).ceil();
  return s < 10 ? s : (s / 5).ceil() * 5;
}
