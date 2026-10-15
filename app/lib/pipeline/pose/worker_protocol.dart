import 'dart:typed_data';

import 'pose_run.dart';

/// Messages between the estimator and web/pose_worker.js, as plain maps (the
/// web layer converts them to and from JS objects; frame messages also carry
/// the transferred ImageBitmap under [WorkerKeys.bitmap]). The JS side uses the
/// same key names; a test checks that pose_worker.js mentions every one.
abstract final class WorkerKeys {
  static const type = 'type';
  static const delegate = 'delegate';
  static const wasmBase = 'wasmBase';
  static const modelUrl = 'modelUrl';
  static const width = 'width';
  static const height = 'height';
  static const rotationDeg = 'rotationDeg';
  static const frame = 'frame';
  static const timestampMs = 'timestampMs';
  static const bitmap = 'bitmap';
  static const detected = 'detected';
  static const lm = 'lm';
  static const wlm = 'wlm';
  static const inferMs = 'inferMs';
  static const reason = 'reason';
  static const detail = 'detail';

  static const all = [
    type, delegate, wasmBase, modelUrl, width, height, rotationDeg, frame, timestampMs, bitmap, //
    detected, lm, wlm, inferMs, reason, detail,
  ];
}

/// Values of [WorkerKeys.type].
abstract final class WorkerTypes {
  static const init = 'init';
  static const frame = 'frame';
  static const close = 'close';
  static const ready = 'ready';
  static const result = 'result';
  static const error = 'error';
  static const closed = 'closed';

  static const all = [init, frame, close, ready, result, error, closed];
}

/// [width] x [height] is the image the model is fed, upright. Decoded frames
/// come in coded orientation; the worker rotates them clockwise by
/// [rotationDeg] and resizes when they differ (D-019 d).
Map<String, Object?> initMessage({
  required PoseDelegate delegate,
  required String wasmBase,
  required String modelUrl,
  required int width,
  required int height,
  required int rotationDeg,
}) => {
  WorkerKeys.type: WorkerTypes.init,
  WorkerKeys.delegate: delegate.wire,
  WorkerKeys.wasmBase: wasmBase,
  WorkerKeys.modelUrl: modelUrl,
  WorkerKeys.width: width,
  WorkerKeys.height: height,
  WorkerKeys.rotationDeg: rotationDeg,
};

Map<String, Object?> frameMessage(int frame, int timestampMs) => {
  WorkerKeys.type: WorkerTypes.frame,
  WorkerKeys.frame: frame,
  WorkerKeys.timestampMs: timestampMs,
};

const closeMessage = {WorkerKeys.type: WorkerTypes.close};

sealed class WorkerReply {
  const WorkerReply();
}

class WorkerReady extends WorkerReply {
  const WorkerReady();
}

class WorkerClosed extends WorkerReply {
  const WorkerClosed();
}

class WorkerFailed extends WorkerReply {
  const WorkerFailed(this.failure);
  final PoseFailure failure;
}

class FrameResult extends WorkerReply {
  FrameResult({
    required this.frame,
    required this.timestampMs,
    required this.detected,
    required this.landmarks,
    required this.world,
    required this.inferMs,
  }) {
    if (landmarks.length != landmarkCount * landmarkFields || world.length != landmarkCount * worldFields) {
      throw PoseFailure(
        PoseFailureReason.workerError,
        'frame $frame: ${landmarks.length} landmark values, ${world.length} world values',
      );
    }
  }

  final int frame;
  final int timestampMs;
  final bool detected;
  final Float32List landmarks;
  final Float32List world;
  final double inferMs;
}

/// The worker's side of a result, for tests and as the schema of record.
Map<String, Object?> encodeResult(FrameResult r) => {
  WorkerKeys.type: WorkerTypes.result,
  WorkerKeys.frame: r.frame,
  WorkerKeys.timestampMs: r.timestampMs,
  WorkerKeys.detected: r.detected,
  WorkerKeys.lm: r.landmarks,
  WorkerKeys.wlm: r.world,
  WorkerKeys.inferMs: r.inferMs,
};

WorkerReply decodeReply(Map<Object?, Object?> m) {
  switch (m[WorkerKeys.type]) {
    case WorkerTypes.ready:
      return const WorkerReady();
    case WorkerTypes.closed:
      return const WorkerClosed();
    case WorkerTypes.error:
      final wire = m[WorkerKeys.reason];
      final reason = PoseFailureReason.values.firstWhere(
        (r) => r.wire == wire,
        orElse: () => PoseFailureReason.workerError,
      );
      return WorkerFailed(PoseFailure(reason, '${m[WorkerKeys.detail]}'));
    case WorkerTypes.result:
      return FrameResult(
        frame: (m[WorkerKeys.frame]! as num).toInt(),
        timestampMs: (m[WorkerKeys.timestampMs]! as num).toInt(),
        detected: m[WorkerKeys.detected]! as bool,
        landmarks: m[WorkerKeys.lm]! as Float32List,
        world: m[WorkerKeys.wlm]! as Float32List,
        inferMs: (m[WorkerKeys.inferMs]! as num).toDouble(),
      );
    default:
      throw PoseFailure(PoseFailureReason.workerError, 'unknown message type ${m[WorkerKeys.type]}');
  }
}
