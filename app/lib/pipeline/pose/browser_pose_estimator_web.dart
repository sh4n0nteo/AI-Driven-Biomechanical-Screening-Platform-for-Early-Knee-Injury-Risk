import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../domain/capture.dart' show isHdrTransfer;
import '../config.dart' show SyncConfig;
import 'delegate_fallback.dart';
import 'frame_timing.dart';
import 'mp4_demux.dart';
import 'pose_run.dart';
import 'worker_protocol.dart';

/// Runs PoseLandmarker on an uploaded clip (a File or Blob) and returns the
/// landmark sequence the Python training path would produce (D-019).
///
/// Frames (D-019 amendment): the clip's samples are read from the in-memory
/// File with slice() and decoded in file order by WebCodecs. Every decoded
/// VideoFrame carries its pts; it must be the next frame in the container's
/// frame list, or the run fails. Each frame becomes an ImageBitmap, is closed,
/// and the bitmap is transferred to web/pose_worker.js. No new sample is fed
/// while [maxInFlight] frames wait for the worker, so memory doesn't grow with
/// the clip. Nothing is stored or sent.
///
/// Clips above 60 fps (D-034): every decoded frame is still checked, but only
/// every n-th (container pts index k divisible by n) goes to the worker, as
/// frame k / n of a 60 fps clip, with its own presentation time.
class BrowserPoseEstimator {
  const BrowserPoseEstimator({
    required this.targetShortEdge,
    this.choice = const DelegateChoice(PoseDelegate.cpu),
  });

  final int targetShortEdge;

  /// The delegate to try (D-020 addendum: GPU, unless the page asked for CPU
  /// or WebGL2 is missing). If the GPU landmarker fails to start, the run
  /// falls back to CPU; [PoseRun.delegate] records what actually ran.
  final DelegateChoice choice;

  static const maxInFlight = 2;
  static const maxDecodeQueue = 2;
  static const wasmBase = 'vendor/tasks-vision/wasm';
  static const modelUrl = 'models/pose_landmarker_heavy.task';

  Future<PoseRun> run(Object clip, {void Function(int done, int total)? onProgress}) async {
    if (web.window.getProperty<JSFunction?>('VideoDecoder'.toJS) == null) {
      throw const PoseFailure(
        PoseFailureReason.unsupportedCodec,
        'This browser does not provide WebCodecs video decoding. Open the app in Chrome over HTTPS or localhost.',
      );
    }
    final blob = clip as web.Blob;
    Future<Uint8List> read(int start, int end) async =>
        (await blob.slice(start, end).arrayBuffer().toDart).toDart.asUint8List();
    final track = await readVideoTrack(read, blob.size);
    if (isHdrTransfer(track.transfer)) {
      throw PoseFailure(PoseFailureReason.hdrVideo, 'HDR video (${track.transfer} transfer, colr box)');
    }
    final decimation =
        SyncConfig.current.decimation(track.fps) ??
        (throw PoseFailure(
          PoseFailureReason.unsupportedTiming,
          '${track.fps} fps is above ${SyncConfig.current.poseTargetFps} fps and not a whole multiple of it',
        ));
    final run = _Run(this, track, decimation, read, onProgress);
    try {
      return await run.go();
    } on PoseFailure catch (f) {
      throw f.withDelegate(run.started ? run.ran : null);
    } finally {
      run.dispose();
    }
  }
}

class _Run {
  _Run(this.config, this.track, this.decimation, this.read, this.onProgress)
    : frames = [for (final k in track.frames) if (k % decimation == 0) k ~/ decimation],
      fps = track.fps / decimation,
      tracker = FrameTracker(track.frames, track.fps),
      size = resizeToShortEdge(track.displayWidth, track.displayHeight, config.targetShortEdge) {
    final n = frames.length;
    for (var i = 0; i < n; i++) {
      rowOf[frames[i]] = i;
    }
    landmarks = Float32List(n * landmarkCount * landmarkFields);
    world = Float32List(n * landmarkCount * worldFields);
    timestamps = Int32List(n);
    detected = List.filled(n, false);
    inferMs = Float64List(n);
  }

  final BrowserPoseEstimator config;
  final VideoTrack track;
  final int decimation;

  /// The analysed rate; [frames] are indices at it.
  final double fps;
  final Future<Uint8List> Function(int start, int end) read;
  final void Function(int done, int total)? onProgress;
  final List<int> frames;
  final FrameTracker tracker;
  final ({int width, int height}) size;

  final rowOf = <int, int>{};
  late final Float32List landmarks;
  late final Float32List world;
  late final Int32List timestamps;
  late final List<bool> detected;
  late final Float64List inferMs;

  Completer<void> ready = Completer<void>();
  final done = Completer<PoseRun>();
  final closed = Completer<void>();
  Completer<void> wake = Completer<void>();
  web.Worker? worker;
  late DelegateChoice ran;
  bool started = false;
  web.VideoDecoder? decoder;
  Future<void> sending = Future.value();
  double modelLoadMs = 0;

  /// Frames out of the decoder, not yet transferred to the worker.
  int converting = 0;

  /// Frames transferred to the worker, result not back yet.
  int inFlight = 0;
  int received = 0;
  bool flushed = false;

  bool get finished => done.isCompleted;

  Future<PoseRun> go() async {
    final description = track.description;
    final decoderConfig = description == null
        ? web.VideoDecoderConfig(codec: track.codec, codedWidth: track.width, codedHeight: track.height)
        : web.VideoDecoderConfig(
            codec: track.codec,
            description: description.toJS,
            codedWidth: track.width,
            codedHeight: track.height,
          );
    final support = await web.VideoDecoder.isConfigSupported(decoderConfig).toDart;
    if (!support.supported) {
      throw PoseFailure(PoseFailureReason.unsupportedCodec, 'this browser cannot decode ${track.codec}');
    }

    // On a first visit, give the offline cache time to finish so the worker can
    // reuse its model download (D-030). If the hand-off stalls or fails, the
    // worker can still fetch the same assets from the server.
    final handOff = web.window.getProperty<JSPromise?>('__aclOffline'.toJS);
    if (handOff != null) {
      try {
        await handOff.toDart.timeout(const Duration(seconds: 10), onTimeout: () => null);
      } catch (_) {
        // Cache availability is optional for a screening.
      }
    }
    final t0 = web.window.performance.now();
    ran = await startWithFallback(config.choice, _start);
    started = true;
    modelLoadMs = web.window.performance.now() - t0;

    final d = decoder = web.VideoDecoder(
      web.VideoDecoderInit(
        output: _onDecoded.toJS,
        error: ((web.DOMException e) => fail(PoseFailure(PoseFailureReason.decodeError, e.message))).toJS,
      ),
    );
    d.ondequeue = ((web.Event _) => _wake()).toJS;
    d.configure(decoderConfig);

    for (final s in track.samples) {
      while (!finished &&
          (converting + inFlight >= BrowserPoseEstimator.maxInFlight ||
              d.decodeQueueSize > BrowserPoseEstimator.maxDecodeQueue)) {
        wake = Completer<void>();
        await Future.any([wake.future, done.future]);
      }
      if (finished) break;
      final bytes = await read(s.offset, s.offset + s.size);
      if (finished) break;
      d.decode(
        web.EncodedVideoChunk(
          web.EncodedVideoChunkInit(
            type: s.isKey ? 'key' : 'delta',
            timestamp: track.timestampUs(s),
            data: bytes.toJS,
          ),
        ),
      );
    }
    if (!finished) {
      try {
        await d.flush().toDart;
      } catch (e) {
        fail(PoseFailure(PoseFailureReason.decodeError, 'flush: $e'));
      }
    }
    flushed = true;
    _maybeFinish();
    return done.future;
  }

  void _onDecoded(web.VideoFrame vf) {
    if (finished) {
      vf.close();
      return;
    }
    // The decoder's colour space covers files whose HDR flag is only in the
    // bitstream (no colr box), which upload validation can't see (D-034).
    final transfer = vf.colorSpace.transfer;
    if (isHdrTransfer(transfer)) {
      vf.close();
      fail(PoseFailure(PoseFailureReason.hdrVideo, 'HDR video ($transfer transfer, decoded frame)'));
      return;
    }
    final int? frame;
    try {
      frame = tracker.observe(vf.timestamp / 1e6);
    } on PoseFailure catch (f) {
      vf.close();
      fail(f);
      return;
    }
    if (frame == null || frame % decimation != 0) {
      vf.close();
      return;
    }
    converting++;
    // Chained, so bitmaps reach the worker in decode-output (= frame) order.
    sending = sending.then((_) => _send(frame! ~/ decimation, vf));
  }

  Future<void> _send(int frame, web.VideoFrame vf) async {
    try {
      if (finished) return;
      final web.ImageBitmap bitmap;
      try {
        bitmap = await web.window.createImageBitmap(vf).toDart;
      } catch (e) {
        fail(PoseFailure(PoseFailureReason.decodeError, 'frame $frame: $e'));
        return;
      }
      if (finished || bitmap.width != track.width || bitmap.height != track.height) {
        bitmap.close();
        if (!finished) {
          fail(
            PoseFailure(
              PoseFailureReason.decodeError,
              'frame $frame is ${bitmap.width}x${bitmap.height}, header says ${track.width}x${track.height}',
            ),
          );
        }
        return;
      }
      final message = frameMessage(frame, timestampMs(frame, fps)).jsify()! as JSObject;
      message.setProperty(WorkerKeys.bitmap.toJS, bitmap);
      worker!.postMessage(message, [bitmap].toJS);
      inFlight++;
    } finally {
      vf.close();
      converting--;
    }
  }

  void _onReply(JSAny? data) {
    final map = data.dartify()! as Map<Object?, Object?>;
    if (finished) {
      if (map[WorkerKeys.type] == WorkerTypes.closed && !closed.isCompleted) closed.complete();
      return;
    }
    try {
      switch (decodeReply(map)) {
        case WorkerReady():
          if (!ready.isCompleted) ready.complete();
        case WorkerClosed():
          if (!closed.isCompleted) closed.complete();
        case WorkerFailed(:final failure) when !ready.isCompleted:
          ready.completeError(failure); // start-up: startWithFallback decides
        case WorkerFailed(:final failure):
          fail(failure);
        case final FrameResult r:
          final row = rowOf[r.frame]!;
          timestamps[row] = r.timestampMs;
          detected[row] = r.detected;
          inferMs[row] = r.inferMs;
          landmarks.setAll(row * landmarkCount * landmarkFields, r.landmarks);
          world.setAll(row * landmarkCount * worldFields, r.world);
          inFlight--;
          received++;
          onProgress?.call(received, frames.length);
          _wake();
          _maybeFinish();
      }
    } on PoseFailure catch (f) {
      fail(f);
    }
  }

  void _wake() {
    if (!wake.isCompleted) wake.complete();
  }

  void _maybeFinish() {
    if (finished || !flushed || converting > 0 || inFlight > 0) return;
    try {
      tracker.finish();
    } on PoseFailure catch (f) {
      fail(f);
      return;
    }
    if (!detected.contains(true)) {
      fail(PoseFailure(PoseFailureReason.noPose, 'no pose in any of ${detected.length} frames'));
      return;
    }
    done.complete(
      PoseRun(
        frames: Int32List.fromList(frames),
        timestampsMs: timestamps,
        detected: detected,
        landmarks: landmarks,
        world: world,
        inferMs: inferMs,
        modelLoadMs: modelLoadMs,
        fps: fps,
        sourceFps: track.fps,
        decimation: decimation,
        width: size.width,
        height: size.height,
        delegate: ran,
      ),
    );
  }

  void fail(PoseFailure f) {
    if (!done.isCompleted) done.completeError(f);
    _wake();
  }

  void _post(Map<String, Object?> m) => worker!.postMessage(m.jsify());

  /// One start-up attempt on [delegate] in a fresh worker. Throws the
  /// worker's PoseFailure (and terminates it) if the landmarker can't start.
  Future<void> _start(PoseDelegate delegate) async {
    ready = Completer<void>();
    final w = worker = web.Worker('pose_worker.js'.toJS, web.WorkerOptions(type: 'module'));
    w.onmessage = ((web.MessageEvent e) => _onReply(e.data)).toJS;
    w.onerror = ((web.Event _) {
      const f = PoseFailure(PoseFailureReason.workerError, 'pose_worker.js failed to load');
      if (ready.isCompleted) {
        fail(f);
      } else {
        ready.completeError(f); // start-up: startWithFallback decides
      }
    }).toJS;
    _post(
      initMessage(
        delegate: delegate,
        wasmBase: BrowserPoseEstimator.wasmBase,
        modelUrl: BrowserPoseEstimator.modelUrl,
        width: size.width,
        height: size.height,
        rotationDeg: track.rotationDeg,
      ),
    );
    try {
      await ready.future.timeout(
        const Duration(seconds: 45),
        onTimeout: () =>
            throw const PoseFailure(PoseFailureReason.modelLoad, 'The pose model did not finish loading.'),
      );
    } catch (_) {
      w.terminate();
      worker = null;
      rethrow;
    }
  }

  /// Closes the decoder and the landmarker, then the worker.
  void dispose() {
    if (decoder != null && decoder!.state != 'closed') decoder!.close();
    final w = worker;
    if (w == null) return;
    _post(closeMessage);
    unawaited(
      closed.future.timeout(const Duration(seconds: 2), onTimeout: () {}).whenComplete(() => w.terminate()),
    );
  }
}
