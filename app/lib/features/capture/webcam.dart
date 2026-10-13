/// Recording a trial with the device camera, behind a conditional import:
/// the web implementation uses getUserMedia and MediaRecorder; the stub
/// keeps tests on the Dart VM compiling and reports "unavailable".
///
/// The stream and the recording never leave the tab: the recording is a
/// blob in memory, cleared when the tab closes. The camera is released as
/// soon as the panel closes or the user turns it off.
library;

import 'package:flutter/foundation.dart';

import 'clip_source.dart';
import 'webcam_stub.dart' if (dart.library.js_interop) 'webcam_web.dart' as impl;

enum WebcamStatus {
  /// Camera off.
  idle,

  /// Waiting for the browser's permission prompt.
  requesting,

  /// Live preview, ready to record.
  live,

  /// Counting down before recording starts.
  countdown,
  recording,

  /// A clip was recorded and is held in memory.
  recorded,

  /// The user or the browser refused camera access.
  denied,

  /// No camera, or the page is not in a secure context.
  unavailable,
}

abstract class WebcamRecorder extends ChangeNotifier {
  WebcamStatus get status;

  /// Seconds left in the countdown (3, 2, 1).
  int get countdown;

  /// Time recorded so far.
  Duration get elapsed;

  /// The finished recording's metadata; the bytes stay in this object.
  PickedClip? get clip;

  /// Platform view type that shows the live preview.
  String get viewType;

  /// Asks for the camera and starts the live preview.
  Future<void> open();

  /// Counts down, then records until [stop] or the maximum clip length.
  void record();
  void stop();

  /// Drops the recording and returns to the live preview.
  void discard();

  /// Releases the camera (the camera light turns off).
  void close();
}

WebcamRecorder createWebcamRecorder() => impl.create();
