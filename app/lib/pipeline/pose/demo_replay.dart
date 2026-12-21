/// The built-in demo trials (D-039): synthetic browser pose results, made by
/// ml/tests/data/make_demo_trials.py, replayed in place of pose. Every later
/// stage is the real pipeline's.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../../domain/domain.dart';
import 'pose_run.dart';

/// [poseMs]: the pose stage's paced duration, so the processing screen reads
/// at the viva; every later stage takes its real time (D-039 §4).
enum DemoTrial {
  a('A', CaptureConfig.twoView, ParticipantSide.right, 5120),
  b('B', CaptureConfig.singleViewFrontal, null, 2680),
  c('C', CaptureConfig.twoView, ParticipantSide.right, 4890),
  d('D', CaptureConfig.twoView, ParticipantSide.right, 4870),
  e('E', CaptureConfig.twoView, ParticipantSide.right, 4980);

  const DemoTrial(this.id, this.config, this.sideCamera, this.poseMs);

  final String id;
  final CaptureConfig config;
  final ParticipantSide? sideCamera;
  final int poseMs;

  String get asset => 'assets/demo/$id.json';

  static DemoTrial? byId(String? id) => DemoTrial.values.where((t) => t.id == id).firstOrNull;
}

/// A browser pose result ({state, result: {frames, timestampsMs, detected,
/// landmarks, world, fps, width, height}}, app/tool/pose_parity.mjs) as a
/// [PoseRun]; null landmark values become NaN.
PoseRun poseRunFromJson(
  Map<String, Object?> js, {
  DelegateChoice delegate = const DelegateChoice(PoseDelegate.cpu),
}) {
  final r = js['result']! as Map<String, Object?>;
  Float32List f32(Object? v) => Float32List.fromList([
    for (final x in v! as List<Object?>) x == null ? double.nan : (x as num).toDouble(),
  ]);
  final frames = Int32List.fromList((r['frames']! as List<Object?>).cast<int>());
  return PoseRun(
    frames: frames,
    timestampsMs: Int32List.fromList((r['timestampsMs']! as List<Object?>).cast<int>()),
    detected: (r['detected']! as List<Object?>).cast<bool>(),
    landmarks: f32(r['landmarks']),
    world: f32(r['world']),
    inferMs: Float64List(frames.length),
    modelLoadMs: 0,
    fps: (r['fps']! as num).toDouble(),
    width: r['width']! as int,
    height: r['height']! as int,
    delegate: delegate,
  );
}

/// The demo clips a run poses: the trial's camera keys, as clip "sources".
List<String> demoClips(DemoTrial trial) => [
  '${trial.id}/frontal',
  if (trial.config == CaptureConfig.twoView) '${trial.id}/lateral',
];

/// Loads each trial's file once. [read] returns an asset's text: the asset
/// bundle in the app, the file system in tests.
class DemoLibrary {
  DemoLibrary(this.read);

  final Future<String> Function(String path) read;
  // Parsed files, not pending futures: a future is bound to the zone that made it.
  final _docs = <DemoTrial, Map<String, Object?>>{};

  Future<Map<String, Object?>> _doc(DemoTrial t) async =>
      _docs[t] ??= jsonDecode(await read(t.asset)) as Map<String, Object?>;

  /// One camera of a trial ('frontal' or 'lateral').
  Future<PoseRun> run(DemoTrial t, String camera, DelegateChoice choice) async =>
      poseRunFromJson((await _doc(t))[camera]! as Map<String, Object?>, delegate: choice);
}

/// The pose runner for demo clips ([demoClips]). It refuses anything else, so a
/// recording can never be scored from synthetic landmarks (D-039 §5).
/// Progress is paced over the trial's [DemoTrial.poseMs] in [steps] reports.
PoseRunner demoPoseRunner(DemoLibrary library, {Future<void> Function(Duration)? delay, int steps = 12}) {
  final wait = delay ?? Future<void>.delayed;
  return (clip, choice, onProgress) async {
    final parts = clip is String ? clip.split('/') : const <String>[];
    final trial = parts.length == 2 ? DemoTrial.byId(parts[0]) : null;
    if (trial == null || !demoClips(trial).contains(clip)) {
      throw ArgumentError.value(clip, 'clip', 'not a demo clip (D-039 §5)');
    }
    final run = await library.run(trial, parts[1], choice);
    for (var i = 1; i <= steps; i++) {
      await wait(Duration(microseconds: (trial.poseMs * 1000 / steps).round()));
      onProgress(i * run.length ~/ steps, run.length);
    }
    return run;
  };
}
