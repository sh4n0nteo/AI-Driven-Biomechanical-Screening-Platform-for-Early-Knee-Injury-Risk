import 'dart:io';
import 'dart:typed_data';

import 'package:acl_screening/pipeline/pose/pose_run.dart';
import 'package:acl_screening/pipeline/pose/worker_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  FrameResult result({int lm = 165, int wlm = 99}) => FrameResult(
    frame: 5,
    timestampMs: 83,
    detected: true,
    landmarks: Float32List.fromList([for (var i = 0; i < lm; i++) i / 7]),
    world: Float32List.fromList([for (var i = 0; i < wlm; i++) -i / 3]),
    inferMs: 12.5,
  );

  test('a result survives encode -> decode unchanged (float32 values exact)', () {
    final r = result();
    final back = decodeReply(encodeResult(r)) as FrameResult;
    expect((back.frame, back.timestampMs, back.detected, back.inferMs), (5, 83, true, 12.5));
    expect(back.landmarks, r.landmarks);
    expect(back.world, r.world);
  });

  test('numbers may arrive as doubles (JS has one number type)', () {
    final m = encodeResult(result())
      ..[WorkerKeys.frame] = 5.0
      ..[WorkerKeys.timestampMs] = 83.0;
    expect((decodeReply(m) as FrameResult).frame, 5);
  });

  test('wrong array lengths are a worker error, not silently reshaped', () {
    expect(
      () => decodeReply(encodeResult(result())..[WorkerKeys.lm] = Float32List(33 * 4)),
      throwsA(isA<PoseFailure>().having((f) => f.reason, 'reason', PoseFailureReason.workerError)),
    );
  });

  test('worker errors map to typed reasons', () {
    final reply = decodeReply({
      WorkerKeys.type: WorkerTypes.error,
      WorkerKeys.reason: 'MODEL_LOAD',
      WorkerKeys.detail: 'x',
    });
    expect((reply as WorkerFailed).failure.reason, PoseFailureReason.modelLoad);
    final unknown = decodeReply({WorkerKeys.type: WorkerTypes.error, WorkerKeys.reason: '??'});
    expect((unknown as WorkerFailed).failure.reason, PoseFailureReason.workerError);
  });

  test('ready, closed and unknown types', () {
    expect(decodeReply({WorkerKeys.type: WorkerTypes.ready}), isA<WorkerReady>());
    expect(decodeReply({WorkerKeys.type: WorkerTypes.closed}), isA<WorkerClosed>());
    expect(() => decodeReply({WorkerKeys.type: 'nope'}), throwsA(isA<PoseFailure>()));
  });

  test('init and frame messages carry the schema keys', () {
    final init = initMessage(
      delegate: PoseDelegate.cpu,
      wasmBase: 'w',
      modelUrl: 'm',
      width: 720,
      height: 1280,
      rotationDeg: 90,
    );
    expect(init[WorkerKeys.delegate], 'CPU');
    expect(
      init.keys,
      containsAll([WorkerKeys.type, WorkerKeys.width, WorkerKeys.height, WorkerKeys.rotationDeg]),
    );
    expect(frameMessage(5, 83), {
      WorkerKeys.type: WorkerTypes.frame,
      WorkerKeys.frame: 5,
      WorkerKeys.timestampMs: 83,
    });
  });

  test('web/pose_worker.js uses every key and message type of the schema', () {
    final js = File('web/pose_worker.js').readAsStringSync();
    for (final name in [...WorkerKeys.all, ...WorkerTypes.all]) {
      expect(js, contains(name), reason: '"$name" missing from pose_worker.js');
    }
    // The worker's error reasons must be ones the Dart side knows.
    final reasons = js.split('\n').where((l) => l.contains('reason')).join('\n');
    final quoted = RegExp(r"'([A-Z_]{4,})'").allMatches(reasons).map((m) => m[1]).toList();
    expect(quoted, isNotEmpty);
    for (final wire in quoted) {
      expect(PoseFailureReason.values.map((r) => r.wire), contains(wire));
    }
  });
}
