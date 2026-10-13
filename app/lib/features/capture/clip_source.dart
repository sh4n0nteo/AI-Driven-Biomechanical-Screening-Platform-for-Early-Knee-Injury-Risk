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
  });

  final String name;
  final String mimeType;
  final int sizeBytes;
  final double? durationSeconds;
  final int? width;
  final int? height;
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
