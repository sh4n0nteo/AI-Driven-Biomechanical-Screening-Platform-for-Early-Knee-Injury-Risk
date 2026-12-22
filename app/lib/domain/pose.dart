/// M2: pose estimation output.
library;

import 'capture.dart';

/// The 33 landmarks of the BlazePose / MediaPipe Pose topology, in index order,
/// so a real pose model's output maps onto this enum by position.
enum PoseLandmark {
  nose,
  leftEyeInner,
  leftEye,
  leftEyeOuter,
  rightEyeInner,
  rightEye,
  rightEyeOuter,
  leftEar,
  rightEar,
  mouthLeft,
  mouthRight,
  leftShoulder,
  rightShoulder,
  leftElbow,
  rightElbow,
  leftWrist,
  rightWrist,
  leftPinky,
  rightPinky,
  leftIndex,
  rightIndex,
  leftThumb,
  rightThumb,
  leftHip,
  rightHip,
  leftKnee,
  rightKnee,
  leftAnkle,
  rightAnkle,
  leftHeel,
  rightHeel,
  leftFootIndex,
  rightFootIndex,
}

/// Number of landmarks per frame.
const int landmarkCount = 33;

enum Side { left, right }

/// Per-side landmark lookups, so kinematics code reads "hip of [side]".
extension SideLandmarks on Side {
  PoseLandmark get shoulder => this == Side.left ? PoseLandmark.leftShoulder : PoseLandmark.rightShoulder;
  PoseLandmark get hip => this == Side.left ? PoseLandmark.leftHip : PoseLandmark.rightHip;
  PoseLandmark get knee => this == Side.left ? PoseLandmark.leftKnee : PoseLandmark.rightKnee;
  PoseLandmark get ankle => this == Side.left ? PoseLandmark.leftAnkle : PoseLandmark.rightAnkle;
  PoseLandmark get heel => this == Side.left ? PoseLandmark.leftHeel : PoseLandmark.rightHeel;
  PoseLandmark get footIndex => this == Side.left ? PoseLandmark.leftFootIndex : PoseLandmark.rightFootIndex;
}

/// One landmark in normalised image coordinates, as pose models report them:
/// x and y in 0..1 of image width and height (y grows downward), z a relative
/// depth on roughly the same scale as x, visibility in 0..1.
class Landmark {
  const Landmark(this.x, this.y, this.z, this.visibility);

  final double x;
  final double y;
  final double z;
  final double visibility;
}

/// The 33 landmarks of one video frame.
class PoseFrame {
  PoseFrame(this.landmarks) : assert(landmarks.length == landmarkCount);

  final List<Landmark> landmarks;

  Landmark operator [](PoseLandmark l) => landmarks[l.index];
}

/// Frames × 33 landmarks from one camera, with its image size and rate.
class LandmarkSequence {
  LandmarkSequence({
    required this.view,
    required this.fps,
    required this.imageWidth,
    required this.imageHeight,
    required this.frames,
  });

  final CameraView view;
  final double fps;
  final int imageWidth;
  final int imageHeight;
  final List<PoseFrame> frames;

  int get length => frames.length;

  double visibility(int frame, PoseLandmark l) => frames[frame][l].visibility;
}

/// Pose output for a trial: always a frontal sequence, plus a sagittal one in
/// two-view capture.
class PoseData {
  const PoseData({required this.frontal, this.sagittal});

  final LandmarkSequence frontal;
  final LandmarkSequence? sagittal;

  double get fps => frontal.fps;
  int get frameCount => frontal.length;
}
