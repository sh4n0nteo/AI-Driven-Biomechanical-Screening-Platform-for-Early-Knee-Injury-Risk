/// M1: video input and validation.
library;

import '../pipeline/config.dart' show SyncConfig;
import 'screening_config.dart';

/// How the trial was filmed.
enum CaptureConfig {
  /// Frontal and side cameras: every LESS item is measurable.
  twoView,

  /// Frontal camera only: sagittal-plane items are estimated or not
  /// measurable, so confidence is reduced (FR13).
  singleViewFrontal,
}

/// Which camera a clip (or landmark sequence) comes from.
enum CameraView { frontal, sagittal }

/// The participant's anatomical side (D-023 a: which side the side camera is
/// on, asked in capture setup; it becomes the pipeline's nearSide).
enum ParticipantSide { left, right }

/// One uploaded or recorded clip. Metadata fields are null until the browser
/// has read them (MIME type and size are known immediately; duration,
/// resolution and frame rate need the video element's metadata).
class VideoClip {
  const VideoClip({
    required this.name,
    required this.mimeType,
    required this.sizeBytes,
    required this.view,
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
  final CameraView view;
  final double? durationSeconds;
  final int? width;
  final int? height;
  final double? fps;

  /// MP4/MOV sample entry type of the video track (e.g. avc1, hvc1, av01),
  /// read from the file header on upload; null when unknown (e.g. WebM).
  final String? codec;

  /// The browser's in-memory handle to the bytes (a File or Blob); null for
  /// tests and once a run no longer needs it. Never stored or sent.
  final Object? source;

  /// The same clip without the byte handle: what a result keeps (D-027 6).
  VideoClip withoutSource() => VideoClip(
    name: name,
    mimeType: mimeType,
    sizeBytes: sizeBytes,
    view: view,
    durationSeconds: durationSeconds,
    width: width,
    height: height,
    fps: fps,
    codec: codec,
  );
}

/// The input to one screening: one clip per camera, or a built-in demo trial.
class VideoInput {
  const VideoInput({required this.frontal, this.sagittal, this.sideCamera, this.demoTrialId});

  /// A built-in demo trial; no file is read.
  const VideoInput.demo(String id) : frontal = null, sagittal = null, sideCamera = null, demoTrialId = id;

  final VideoClip? frontal;
  final VideoClip? sagittal;

  /// Two-view only: the participant's side the side camera films (D-023 a).
  /// Asked, never inferred; null until the user chooses.
  final ParticipantSide? sideCamera;

  /// Set for built-in demo trials (e.g. "A"), null for uploads.
  final String? demoTrialId;

  bool get isDemo => demoTrialId != null;

  /// The same input without the clips' byte handles (D-027 6).
  VideoInput withoutSources() => isDemo
      ? this
      : VideoInput(frontal: frontal?.withoutSource(), sagittal: sagittal?.withoutSource(), sideCamera: sideCamera);
}

enum ValidationSeverity { error, warning }

enum ValidationCode {
  unsupportedFormat,
  tooShort,
  tooLong,
  resolutionTooLow,
  frameRateTooLow,
  frameRateBelowRecommended,
  missingSideView,

  /// Two-view: the side camera's side (participant's left / right) was not
  /// chosen (D-023 a).
  missingSideCameraSide,

  /// Two-view: the clips' frame rates differ beyond SYNC_FPS_REL_TOLERANCE;
  /// nothing is resampled (D-023 b).
  frameRateMismatch,

  /// Two-view: the clips' display aspect ratios differ beyond
  /// SYNC_ASPECT_REL_TOLERANCE (portrait vs landscape, D-023 b).
  orientationMismatch,

  /// HEVC (the iPhone camera's default "High Efficiency" format): the pose
  /// pipeline can't decode it yet. The fix is a camera setting.
  unsupportedCodecHevc,

  /// AV1: the pose pipeline can't decode it yet. The fix is an H.264 export.
  unsupportedCodecAv1,
}

/// The validation code for a video track's MP4/MOV sample entry type, or null
/// when the pose pipeline can decode it (H.264 avc1/avc3, VP9 vp09) or it is
/// unknown. Shared by upload validation and the pose pipeline's failures.
ValidationCode? codecIssue(String? sampleEntry) => switch (sampleEntry) {
  'hvc1' || 'hev1' || 'dvh1' || 'dvhe' => ValidationCode.unsupportedCodecHevc,
  'av01' => ValidationCode.unsupportedCodecAv1,
  _ => null,
};

class ValidationIssue {
  const ValidationIssue(this.code, this.severity, {this.view});

  final ValidationCode code;
  final ValidationSeverity severity;
  final CameraView? view;

  @override
  bool operator ==(Object other) =>
      other is ValidationIssue && other.code == code && other.severity == severity && other.view == view;

  @override
  int get hashCode => Object.hash(code, severity, view);

  @override
  String toString() => 'ValidationIssue($code, $severity, $view)';
}

/// Checks one clip against the capture requirements. Errors block the run;
/// warnings are shown but allow it.
List<ValidationIssue> validateClip(VideoClip clip) {
  final issues = <ValidationIssue>[];
  void error(ValidationCode c) => issues.add(ValidationIssue(c, ValidationSeverity.error, view: clip.view));
  void warn(ValidationCode c) => issues.add(ValidationIssue(c, ValidationSeverity.warning, view: clip.view));

  if (!acceptedVideoMimeTypes.contains(clip.mimeType)) error(ValidationCode.unsupportedFormat);
  final codec = codecIssue(clip.codec);
  if (codec != null) error(codec);

  final duration = clip.durationSeconds;
  if (duration != null) {
    if (duration < minClipSeconds) error(ValidationCode.tooShort);
    if (duration > maxClipSeconds) error(ValidationCode.tooLong);
  }

  final w = clip.width;
  final h = clip.height;
  if (w != null && h != null && (w < h ? w : h) < minShortSidePx) error(ValidationCode.resolutionTooLow);

  final fps = clip.fps;
  if (fps != null) {
    if (fps < minFps) {
      error(ValidationCode.frameRateTooLow);
    } else if (fps < recommendedFps) {
      warn(ValidationCode.frameRateBelowRecommended);
    }
  }
  return issues;
}

/// Validates a whole input for a capture configuration.
List<ValidationIssue> validateInput(VideoInput input, CaptureConfig config) {
  if (input.isDemo) return const [];
  final issues = <ValidationIssue>[];
  final frontal = input.frontal;
  if (frontal != null) issues.addAll(validateClip(frontal));
  if (config == CaptureConfig.twoView) {
    void error(ValidationCode c) => issues.add(ValidationIssue(c, ValidationSeverity.error));
    if (input.sideCamera == null) error(ValidationCode.missingSideCameraSide);
    final sagittal = input.sagittal;
    if (sagittal == null) {
      error(ValidationCode.missingSideView);
    } else {
      issues.addAll(validateClip(sagittal));
      if (frontal != null) {
        for (final c in _pairIssues(frontal, sagittal)) {
          error(c);
        }
      }
    }
  }
  return issues;
}

/// D-023 b: the two clips must share a frame rate and an orientation. Checked
/// only when both values are known (the sync re-checks fps when it runs).
List<ValidationCode> _pairIssues(VideoClip a, VideoClip b) {
  final sync = SyncConfig.current;
  final (fa, fb) = (a.fps, b.fps);
  final (wa, ha, wb, hb) = (a.width, a.height, b.width, b.height);
  return [
    if (fa != null && fb != null && SyncConfig.differ(fa, fb, sync.fpsRelTolerance))
      ValidationCode.frameRateMismatch,
    if (wa != null &&
        ha != null &&
        wb != null &&
        hb != null &&
        SyncConfig.differ(wa / ha, wb / hb, sync.aspectRelTolerance))
      ValidationCode.orientationMismatch,
  ];
}

bool hasBlockingIssues(List<ValidationIssue> issues) =>
    issues.any((i) => i.severity == ValidationSeverity.error);
