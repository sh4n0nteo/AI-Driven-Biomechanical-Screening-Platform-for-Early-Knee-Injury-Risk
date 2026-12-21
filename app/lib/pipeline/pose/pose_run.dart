import 'dart:typed_data';

import '../../domain/pose_delegate.dart';

export '../../domain/pose_delegate.dart';

/// Number of BlazePose landmarks per frame.
const landmarkCount = 33;

/// Values per normalised landmark: x, y, z, visibility, presence.
const landmarkFields = 5;

/// Values per world landmark: x, y, z (metres, hip-centred, y down).
const worldFields = 3;

/// The browser's raw pose output for one clip: what the Python raw parquet
/// (`extraction.py`, schema "pose-raw 1") holds, for the frames the container
/// actually has (D-019 b). Python also writes rows for missing pts
/// (decoded = false); here they are simply absent from [frames].
///
/// Conventions as in extraction.py: normalised x, y in [0, 1] of [width] /
/// [height], image y down; z relative depth on the x scale. Laterality is the
/// model's: odd indices = participant's left. Undetected frames hold NaN.
class PoseRun {
  PoseRun({
    required this.frames,
    required this.timestampsMs,
    required this.detected,
    required this.landmarks,
    required this.world,
    required this.inferMs,
    required this.modelLoadMs,
    required this.fps,
    required this.width,
    required this.height,
    required this.delegate,
    double? sourceFps,
    this.decimation = 1,
  }) : sourceFps = sourceFps ?? fps,
       assert(landmarks.length == frames.length * landmarkCount * landmarkFields),
       assert(world.length == frames.length * landmarkCount * worldFields);

  /// Container pts index of each row, strictly increasing.
  final Int32List frames;
  final Int32List timestampsMs;
  final List<bool> detected;

  /// Row-major [row][landmark][x, y, z, visibility, presence].
  final Float32List landmarks;

  /// Row-major [row][landmark][x, y, z].
  final Float32List world;

  /// Wall time of each detectForVideo call in the worker.
  final Float64List inferMs;

  /// Worker start to landmarker ready (wasm + model load), milliseconds.
  final double modelLoadMs;

  /// The analysed frame rate: [sourceFps] / [decimation] (D-034). Every later
  /// stage works at this rate, and [frames] are indices at it.
  final double fps;

  /// The container's frame rate, and how many of its frames make one analysed
  /// frame (1, or 2 / 4 for 120 / 240 fps clips: every n-th frame, D-034).
  final double sourceFps;
  final int decimation;

  /// Size of the image the model saw (after any resize), in pixels.
  final int width;
  final int height;

  /// The delegate that actually ran, with the reason when it is the CPU
  /// fallback. It selects the range a result from this run shows (D-020).
  final DelegateChoice delegate;

  int get length => frames.length;
}

/// Why a run failed. The wire names are what the harness reads.
enum PoseFailureReason {
  /// An expected container frame never came out of the decoder (D-019 a).
  droppedFrame('DROPPED_FRAME'),

  /// A decoded frame is not the next one in the container's frame list.
  unexpectedFrame('UNEXPECTED_FRAME'),
  decodeError('DECODE_ERROR'),

  /// Not a single frame had a pose.
  noPose('NO_POSE'),
  unsupportedContainer('UNSUPPORTED_CONTAINER'),

  /// A codec this app or this browser's VideoDecoder can't decode.
  unsupportedCodec('UNSUPPORTED_CODEC'),

  /// Frame times are not whole frames at one rate (variable frame rate).
  unsupportedTiming('UNSUPPORTED_TIMING'),
  rotationMismatch('ROTATION_MISMATCH'),

  /// HDR frames (HLG or PQ transfer), refused until a validated correction
  /// exists (D-034: Chrome renders them about 30 % darker than SDR).
  hdrVideo('HDR_VIDEO'),
  modelLoad('MODEL_LOAD'),
  workerError('WORKER_ERROR');

  const PoseFailureReason(this.wire);
  final String wire;
}

class PoseFailure implements Exception {
  const PoseFailure(this.reason, this.detail, {this.codec, this.delegate});

  final PoseFailureReason reason;
  final String detail;

  /// The sample entry type (e.g. hvc1, av01) for [PoseFailureReason.unsupportedCodec].
  final String? codec;

  /// The delegate that was running when the run failed (null if it failed
  /// before the landmarker started).
  final DelegateChoice? delegate;

  PoseFailure withDelegate(DelegateChoice? d) => PoseFailure(reason, detail, codec: codec, delegate: d);

  @override
  String toString() => '${reason.wire}: $detail';
}

/// Runs pose on one clip (a File or Blob). In the app: [BrowserPoseEstimator]
/// for recordings and the demo replay for built-in trials (D-039); in VM
/// tests: a replay of stored landmarks.
typedef PoseRunner =
    Future<PoseRun> Function(
      Object clip,
      DelegateChoice choice,
      void Function(int done, int total) onProgress,
    );
