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
    this.transfer,
    this.source,
  });

  final String name;
  final String mimeType;
  final int sizeBytes;
  final CameraView view;
  final double? durationSeconds;
  final int? width;
  final int? height;
  /// The container's frame rate, from the header (the source rate, D-034).
  final double? fps;

  /// D-034: source frames per analysed frame (1; 2 / 4 at 120 / 240 fps), or
  /// null when the rate is unknown or refused (above 60 fps, not a multiple).
  int? get decimation => fps == null ? null : SyncConfig.current.decimation(fps!);

  /// The rate the pipeline analyses: [fps] / [decimation].
  double? get analysisFps => decimation == null ? null : fps! / decimation!;

  /// MP4/MOV sample entry type of the video track (e.g. avc1, hvc1, av01),
  /// read from the file header on upload; null when unknown (e.g. WebM).
  final String? codec;

  /// Transfer function from the MP4/MOV colr box ('hlg', 'pq', ...), read on
  /// upload; null when the header has none (D-034).
  final String? transfer;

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
    transfer: transfer,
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

  /// Above 60 fps and not 120 / 240 fps (a whole multiple of 60): it can't be
  /// analysed at 60 fps by keeping every n-th frame (D-034).
  frameRateNotMultiple,

  /// HDR video (HLG or PQ transfer): Chrome renders it about 30 % darker than
  /// SDR, so it is refused until a validated correction exists (D-034, D-036).
  hdrVideo,

  /// Dolby Vision sample entries (dvh1, dvhe). Plain HEVC (hvc1, hev1, the
  /// iPhone's "High Efficiency") is decoded since D-034.
  unsupportedCodecDolbyVision,

  /// AV1: the pose pipeline can't decode it yet. The fix is an H.264 export.
  unsupportedCodecAv1,
}

/// The validation code for a video track's MP4/MOV sample entry type, or null
/// when the pose pipeline can decode it (H.264 avc1/avc3, HEVC hvc1/hev1 in
/// browsers that have it, VP9 vp09) or it is unknown. Shared by upload validation and the pose pipeline's failures.
ValidationCode? codecIssue(String? sampleEntry) => switch (sampleEntry) {
  'dvh1' || 'dvhe' => ValidationCode.unsupportedCodecDolbyVision,
  'av01' => ValidationCode.unsupportedCodecAv1,
  _ => null,
};

/// HLG or PQ: HDR, refused (D-034). WebCodecs' VideoColorSpace names.
bool isHdrTransfer(String? transfer) => transfer == 'hlg' || transfer == 'pq';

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
  if (codec != null) {
    error(codec);
  } else if (isHdrTransfer(clip.transfer)) {
    error(ValidationCode.hdrVideo);
  }

  final duration = clip.durationSeconds;
  if (duration != null) {
    if (duration < minClipSeconds) error(ValidationCode.tooShort);
    if (duration > maxClipSeconds) error(ValidationCode.tooLong);
  }

  final w = clip.width;
  final h = clip.height;
  if (w != null && h != null && (w < h ? w : h) < minShortSidePx) error(ValidationCode.resolutionTooLow);

  final fps = clip.analysisFps;
  if (clip.fps != null && fps == null) {
    error(ValidationCode.frameRateNotMultiple);
  } else if (fps != null) {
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

/// D-023 b: the two clips must share a frame rate (the analysed one, D-034)
/// and an orientation. Checked
/// only when both values are known (the sync re-checks fps when it runs).
List<ValidationCode> _pairIssues(VideoClip a, VideoClip b) {
  final sync = SyncConfig.current;
  final (fa, fb) = (a.analysisFps, b.analysisFps);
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
