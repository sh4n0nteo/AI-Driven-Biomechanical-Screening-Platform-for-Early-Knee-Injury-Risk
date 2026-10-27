/// Browser file access for the capture screen, behind a conditional import:
/// the web implementation uses package:web (file input, drag and drop,
/// <video> metadata); the stub keeps the Dart VM (tests) compiling.
library;

import 'dart:typed_data';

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
    this.transfer,
    this.source,
    this.firstFrame,
  });

  final String name;
  final String mimeType;
  final int sizeBytes;
  final double? durationSeconds;
  final int? width;
  final int? height;

  /// Read from the MP4/MOV header (a <video> element doesn't expose it).
  final double? fps;

  /// MP4/MOV video sample entry type (avc1, hvc1, av01, ...) from the file
  /// header; null for other containers or if the header could not be read.
  final String? codec;

  /// Transfer function from the colr box ('hlg', 'pq', ...), or null (D-034).
  final String? transfer;

  /// The browser's handle to the bytes (a File), held in memory only. The
  /// real pipeline decodes frames from it (D-019); nothing is stored or sent.
  final Object? source;

  /// A JPEG of the clip's first frame, shown on the capture card so the
  /// user can see they picked the right clip. Made in this tab from the
  /// in-memory file; never stored or sent. Null if the browser could not
  /// decode a frame in time.
  final Uint8List? firstFrame;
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
