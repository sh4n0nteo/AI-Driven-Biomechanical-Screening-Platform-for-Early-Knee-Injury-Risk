import 'clip_source.dart';
import 'webcam.dart';

/// Outside a browser there is no camera.
class _StubRecorder extends WebcamRecorder {
  @override
  WebcamStatus get status => WebcamStatus.unavailable;
  @override
  int get countdown => 0;
  @override
  Duration get elapsed => Duration.zero;
  @override
  PickedClip? get clip => null;
  @override
  String get viewType => 'webcam-preview-stub';
  @override
  Future<void> open() async {}
  @override
  void record() {}
  @override
  void stop() {}
  @override
  void discard() {}
  @override
  void close() {}
}

WebcamRecorder create() => _StubRecorder();
