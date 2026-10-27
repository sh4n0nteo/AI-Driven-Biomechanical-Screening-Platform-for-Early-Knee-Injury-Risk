import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../domain/screening_config.dart';
import '../../pipeline/pose/mp4_demux.dart';
import 'clip_source.dart';

class _WebClipSource implements ClipSource {
  _WebClipSource() {
    _onDragOver = ((web.DragEvent e) {
      e.preventDefault();
      if (!_active) {
        _active = true;
        _dragActive.add(true);
      }
    }).toJS;
    _onDragLeave = ((web.DragEvent e) {
      // relatedTarget is null when the drag leaves the window.
      if (e.relatedTarget == null) _setInactive();
    }).toJS;
    _onDrop = ((web.DragEvent e) {
      e.preventDefault();
      _setInactive();
      final files = e.dataTransfer?.files;
      if (files != null && files.length > 0) unawaited(_read(files.item(0)!).then(_drops.add));
    }).toJS;
    web.window.addEventListener('dragover', _onDragOver);
    web.window.addEventListener('dragleave', _onDragLeave);
    web.window.addEventListener('drop', _onDrop);
  }

  final _drops = StreamController<PickedClip>.broadcast();
  final _dragActive = StreamController<bool>.broadcast();
  bool _active = false;
  late final JSFunction _onDragOver;
  late final JSFunction _onDragLeave;
  late final JSFunction _onDrop;

  void _setInactive() {
    if (_active) {
      _active = false;
      _dragActive.add(false);
    }
  }

  @override
  Stream<PickedClip> get drops => _drops.stream;

  @override
  Stream<bool> get dragActive => _dragActive.stream;

  @override
  Future<PickedClip?> pick() {
    final completer = Completer<PickedClip?>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = acceptedVideoMimeTypes.join(',');
    input.addEventListener(
      'change',
      ((web.Event _) {
        final file = input.files?.item(0);
        if (file == null) {
          completer.complete(null);
        } else {
          unawaited(_read(file).then(completer.complete));
        }
      }).toJS,
    );
    input.addEventListener('cancel', ((web.Event _) => completer.complete(null)).toJS);
    input.click();
    return completer.future;
  }

  /// Reads duration and resolution with an off-screen <video> element on a
  /// local blob: URL (an in-memory read, not a network request); codec and
  /// frame rate from the MP4/MOV header, read with slice().
  Future<PickedClip> _read(web.File file) async {
    final url = web.URL.createObjectURL(file);
    final video = web.HTMLVideoElement()
      ..preload = 'metadata'
      ..muted = true;
    final done = Completer<void>();
    video.addEventListener('loadedmetadata', ((web.Event _) => done.complete()).toJS);
    video.addEventListener('error', ((web.Event _) => done.complete()).toJS);
    video.src = url;
    await done.future.timeout(const Duration(seconds: 5), onTimeout: () {});
    final ok = video.videoWidth > 0;
    final duration = video.duration;
    final firstFrame = ok ? await _firstFrame(video) : null;
    web.URL.revokeObjectURL(url);
    // The codec from the MP4/MOV header (moov only, read with slice(): the
    // file stays in memory), so HEVC and AV1 get their fix before the run.
    Future<Uint8List> read(int start, int end) async =>
        (await file.slice(start, end).arrayBuffer().toDart).toDart.asUint8List();
    final codec = await videoSampleEntry(read, file.size);
    // Browsers don't expose a file's frame rate; the header has it (D-019 b),
    // and two-view needs it to check both clips match (D-023 b).
    final fps = await videoFps(read, file.size);
    final transfer = await videoTransfer(read, file.size);
    return PickedClip(
      name: file.name,
      mimeType: file.type,
      sizeBytes: file.size,
      durationSeconds: ok && duration.isFinite ? duration : null,
      width: ok ? video.videoWidth : null,
      height: ok ? video.videoHeight : null,
      fps: fps,
      codec: codec,
      transfer: transfer,
      source: file,
      firstFrame: firstFrame,
    );
  }

  /// Draws the clip's first frame, 480 px wide (sharp enough for the
  /// processing preview, D-033), to an off-screen canvas and
  /// returns it as JPEG bytes. The canvas reads the same local blob: URL, so
  /// nothing leaves the tab. Null if the frame doesn't decode within the
  /// timeout (e.g. a codec this browser can't play): the card then shows its
  /// icon, and the codec check reports the problem as before.
  Future<Uint8List?> _firstFrame(web.HTMLVideoElement video) async {
    final seeked = Completer<void>();
    void finish(web.Event _) {
      if (!seeked.isCompleted) seeked.complete();
    }

    video
      ..addEventListener('seeked', finish.toJS)
      ..addEventListener('error', finish.toJS)
      ..preload = 'auto'
      // Not 0: seeking to the current position fires no 'seeked' event.
      ..currentTime = 0.001;
    await seeked.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    // HAVE_CURRENT_DATA: a frame is available to draw.
    if (video.readyState < 2) return null;
    const width = 480;
    final height = (width * video.videoHeight / video.videoWidth).round();
    final canvas = web.HTMLCanvasElement()
      ..width = width
      ..height = height;
    (canvas.getContext('2d')! as web.CanvasRenderingContext2D).drawImage(video, 0, 0, width, height);
    final blob = Completer<web.Blob?>();
    canvas.toBlob(((web.Blob? b) => blob.complete(b)).toJS, 'image/jpeg', 0.8.toJS);
    final b = await blob.future;
    return b == null ? null : (await b.arrayBuffer().toDart).toDart.asUint8List();
  }

  @override
  void dispose() {
    web.window.removeEventListener('dragover', _onDragOver);
    web.window.removeEventListener('dragleave', _onDragLeave);
    web.window.removeEventListener('drop', _onDrop);
    unawaited(_drops.close());
    unawaited(_dragActive.close());
  }
}

ClipSource createClipSource() => _WebClipSource();
