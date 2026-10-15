/// Browser file access for the capture screen, behind a conditional import:
/// the web implementation uses package:web (file input, drag and drop,
/// <video> metadata); the stub keeps the Dart VM (tests) compiling.
library;

import 'clip_source_stub.dart' if (dart.library.js_interop) 'clip_source_web.dart' as impl;

/// A clip the user chose, with whatever metadata the browser could read.
/// The file bytes stay in the browser; nothing is uploaded.
class PickedClip {
  const PickedClip({
    required this.name,
    required this.mimeType,
    required this.sizeBytes,
    this.durationSeconds,
    this.width,
    this.height,
    this.fps,
    this.codec,
    this.source,
  });

  final String name;
  final String mimeType;
  final int sizeBytes;
  final double? durationSeconds;
  final int? width;
  final int? height;

  /// Known for webcam recordings (from the camera track); a file's frame rate
  /// cannot be read from a <video> element.
  final double? fps;

  /// MP4/MOV video sample entry type (avc1, hvc1, av01, ...) from the file
  /// header; null for other containers or if the header could not be read.
  final String? codec;

  /// The browser's handle to the bytes (a File for uploads, a Blob for
  /// webcam recordings), held in memory only. The mock pipeline never reads
  /// it; the real pose model will decode frames from it.
  final Object? source;
}

abstract interface class ClipSource {
  /// Opens the file chooser. Null if the user cancels.
  Future<PickedClip?> pick();

  /// Files dropped anywhere on the window.
  Stream<PickedClip> get drops;

  /// True while a file is being dragged over the window.
  Stream<bool> get dragActive;

  void dispose();
}

ClipSource createClipSource() => impl.createClipSource();
