import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import '../../domain/screening_config.dart';
import 'clip_source.dart';
import 'webcam.dart';

int _instances = 0;

class _WebRecorder extends WebcamRecorder {
  _WebRecorder() : viewType = 'webcam-preview-${_instances++}' {
    _video = web.HTMLVideoElement()
      ..autoplay = true
      ..muted = true
      ..playsInline = true
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      // Mirrored, like a mirror: easier to frame yourself. The recording
      // itself is not mirrored.
      ..style.transform = 'scaleX(-1)';
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) => _video);
  }

  @override
  final String viewType;
  late final web.HTMLVideoElement _video;

  web.MediaStream? _stream;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = [];
  Timer? _timer;
  DateTime? _startedAt;

  WebcamStatus _status = WebcamStatus.idle;
  int _countdown = 0;
  Duration _elapsed = Duration.zero;
  PickedClip? _clip;

  @override
  WebcamStatus get status => _status;
  @override
  int get countdown => _countdown;
  @override
  Duration get elapsed => _elapsed;
  @override
  PickedClip? get clip => _clip;

  void _set(WebcamStatus s) {
    _status = s;
    notifyListeners();
  }

  @override
  Future<void> open() async {
    final navigator = web.window.navigator as JSObject;
    if (!web.window.isSecureContext || !navigator.has('mediaDevices')) {
      _set(WebcamStatus.unavailable);
      return;
    }
    _set(WebcamStatus.requesting);
    try {
      final constraints = web.MediaStreamConstraints(
        video: {
          'width': {'ideal': 1280},
          'height': {'ideal': 720},
          'frameRate': {'ideal': recommendedFps},
          'facingMode': 'user',
        }.jsify()!,
        audio: false.toJS,
      );
      final stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;
      _stream = stream;
      _video.srcObject = stream;
      _set(WebcamStatus.live);
    } on Object catch (e) {
      // NotAllowedError / SecurityError: the user or a policy said no.
      final denied = '$e'.contains('NotAllowed') || '$e'.contains('Security') || '$e'.contains('Permission');
      _set(denied ? WebcamStatus.denied : WebcamStatus.unavailable);
    }
  }

  @override
  void record() {
    if (_stream == null) return;
    _countdown = 3;
    _set(WebcamStatus.countdown);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      _countdown--;
      if (_countdown > 0) {
        notifyListeners();
      } else {
        t.cancel();
        _startRecording();
      }
    });
  }

  String _mimeType() {
    for (final m in ['video/webm;codecs=vp9', 'video/webm;codecs=vp8', 'video/webm', 'video/mp4']) {
      if (web.MediaRecorder.isTypeSupported(m)) return m;
    }
    return '';
  }

  void _startRecording() {
    final stream = _stream;
    if (stream == null) return;
    _chunks.clear();
    final mime = _mimeType();
    final recorder = web.MediaRecorder(stream, web.MediaRecorderOptions(mimeType: mime));
    recorder.ondataavailable = ((web.BlobEvent e) {
      if (e.data.size > 0) _chunks.add(e.data);
    }).toJS;
    recorder.onstop = ((web.Event _) => _finish(mime)).toJS;
    recorder.start(250);
    _recorder = recorder;
    _startedAt = DateTime.now();
    _elapsed = Duration.zero;
    _set(WebcamStatus.recording);
    _timer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      _elapsed = DateTime.now().difference(_startedAt!);
      // Never record longer than the pipeline accepts.
      if (_elapsed.inMilliseconds >= maxClipSeconds * 1000) {
        stop();
      } else {
        notifyListeners();
      }
    });
  }

  @override
  void stop() {
    _timer?.cancel();
    if (_status == WebcamStatus.countdown) {
      _set(WebcamStatus.live);
      return;
    }
    if (_recorder?.state == 'recording') _recorder!.stop();
  }

  void _finish(String mime) {
    final type = mime.split(';').first;
    final blob = web.Blob(_chunks.toJS, web.BlobPropertyBag(type: type));
    _chunks.clear();
    final settings = _stream?.getVideoTracks().toDart.firstOrNull?.getSettings() as JSObject?;
    final fps = settings?.getProperty<JSNumber?>('frameRate'.toJS)?.toDartDouble;
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    _clip = PickedClip(
      name: 'webcam-${two(t.hour)}${two(t.minute)}${two(t.second)}.${type == 'video/mp4' ? 'mp4' : 'webm'}',
      mimeType: type,
      sizeBytes: blob.size,
      durationSeconds: _elapsed.inMilliseconds / 1000,
      width: _video.videoWidth == 0 ? null : _video.videoWidth,
      height: _video.videoHeight == 0 ? null : _video.videoHeight,
      fps: fps,
      source: blob,
    );
    _set(WebcamStatus.recorded);
  }

  @override
  void discard() {
    _clip = null;
    _elapsed = Duration.zero;
    _set(_stream == null ? WebcamStatus.idle : WebcamStatus.live);
  }

  @override
  void close() {
    _timer?.cancel();
    if (_recorder?.state == 'recording') _recorder!.stop();
    _recorder = null;
    for (final track in _stream?.getTracks().toDart ?? const <web.MediaStreamTrack>[]) {
      track.stop();
    }
    _stream = null;
    _video.srcObject = null;
    if (_status != WebcamStatus.recorded) _set(WebcamStatus.idle);
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}

WebcamRecorder create() => _WebRecorder();
