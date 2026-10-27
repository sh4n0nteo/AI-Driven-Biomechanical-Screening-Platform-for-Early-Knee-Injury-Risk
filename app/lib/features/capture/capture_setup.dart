import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import 'clip_source.dart';

/// The New screening form: capture configuration and the chosen clips.
/// Kept in a provider (in memory) so it survives a trip to processing and
/// back ("Try again").
class CaptureSetup {
  const CaptureSetup({this.config = CaptureConfig.twoView, this.frontal, this.sagittal, this.sideCamera});

  final CaptureConfig config;
  final PickedClip? frontal;
  final PickedClip? sagittal;

  /// Two-view: the participant's side the side camera films (D-023 a).
  final ParticipantSide? sideCamera;

  PickedClip? clipFor(CameraView view) => view == CameraView.frontal ? frontal : sagittal;

  List<CameraView> get requiredViews => config == CaptureConfig.twoView
      ? const [CameraView.frontal, CameraView.sagittal]
      : const [CameraView.frontal];

  static VideoClip toVideoClip(PickedClip c, CameraView view) => VideoClip(
    name: c.name,
    mimeType: c.mimeType,
    sizeBytes: c.sizeBytes,
    view: view,
    durationSeconds: c.durationSeconds,
    width: c.width,
    height: c.height,
    fps: c.fps,
    codec: c.codec,
    transfer: c.transfer,
    source: c.source,
  );

  List<ValidationIssue> issuesFor(CameraView view) {
    final clip = clipFor(view);
    return clip == null ? const [] : validateClip(toVideoClip(clip, view));
  }

  VideoInput get input => VideoInput(
    frontal: frontal == null ? null : toVideoClip(frontal!, CameraView.frontal),
    sagittal: config == CaptureConfig.twoView && sagittal != null
        ? toVideoClip(sagittal!, CameraView.sagittal)
        : null,
    sideCamera: config == CaptureConfig.twoView ? sideCamera : null,
  );

  /// Issues of the input as a whole (no single clip): side choice, frame-rate
  /// and orientation match (D-023), a missing side clip.
  List<ValidationIssue> get inputIssues => [
    for (final i in validateInput(input, config))
      if (i.view == null) i,
  ];

  bool get ready =>
      requiredViews.every((v) => clipFor(v) != null) && !hasBlockingIssues(validateInput(input, config));
}

class CaptureSetupNotifier extends Notifier<CaptureSetup> {
  @override
  CaptureSetup build() => const CaptureSetup();

  void setConfig(CaptureConfig config) => state = CaptureSetup(
    config: config,
    frontal: state.frontal,
    sagittal: state.sagittal,
    sideCamera: state.sideCamera,
  );

  void setClip(CameraView view, PickedClip? clip) => state = CaptureSetup(
    config: state.config,
    frontal: view == CameraView.frontal ? clip : state.frontal,
    sagittal: view == CameraView.sagittal ? clip : state.sagittal,
    sideCamera: state.sideCamera,
  );

  void setSideCamera(ParticipantSide side) => state = CaptureSetup(
    config: state.config,
    frontal: state.frontal,
    sagittal: state.sagittal,
    sideCamera: side,
  );

  /// A dropped file fills the first empty required slot, else the front one.
  void drop(PickedClip clip) {
    final empty = state.requiredViews.where((v) => state.clipFor(v) == null).firstOrNull;
    setClip(empty ?? CameraView.frontal, clip);
  }
}

final captureSetupProvider = NotifierProvider<CaptureSetupNotifier, CaptureSetup>(CaptureSetupNotifier.new);
