import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

VideoClip _clip({
  String mime = 'video/mp4',
  double? seconds = 3,
  int? w = 1080,
  int? h = 1920,
  double? fps = 60,
  CameraView view = CameraView.frontal,
}) => VideoClip(
  name: 'trial.mp4',
  mimeType: mime,
  sizeBytes: 1000,
  view: view,
  durationSeconds: seconds,
  width: w,
  height: h,
  fps: fps,
);

Set<ValidationCode> _codes(List<ValidationIssue> issues) => issues.map((i) => i.code).toSet();

void main() {
  test('a good clip has no issues', () => expect(validateClip(_clip()), isEmpty));

  test('unsupported container is an error', () {
    final issues = validateClip(_clip(mime: 'video/x-msvideo'));
    expect(_codes(issues), {ValidationCode.unsupportedFormat});
    expect(hasBlockingIssues(issues), isTrue);
  });

  test('duration, resolution and frame rate limits', () {
    expect(_codes(validateClip(_clip(seconds: 0.5))), {ValidationCode.tooShort});
    expect(_codes(validateClip(_clip(seconds: 60))), {ValidationCode.tooLong});
    expect(_codes(validateClip(_clip(w: 360, h: 640))), {ValidationCode.resolutionTooLow});
    expect(_codes(validateClip(_clip(fps: 24))), {ValidationCode.frameRateTooLow});
  });

  test('30 fps is allowed with a warning (60 recommended)', () {
    final issues = validateClip(_clip(fps: 30));
    expect(_codes(issues), {ValidationCode.frameRateBelowRecommended});
    expect(hasBlockingIssues(issues), isFalse);
  });

  test('metadata not yet read does not block', () {
    expect(validateClip(_clip(seconds: null, w: null, h: null, fps: null)), isEmpty);
  });

  test('two-view capture requires a side clip', () {
    final issues = validateInput(VideoInput(frontal: _clip()), CaptureConfig.twoView);
    expect(_codes(issues), {ValidationCode.missingSideView});
    expect(validateInput(VideoInput(frontal: _clip()), CaptureConfig.singleViewFrontal), isEmpty);
  });

  test('demo inputs skip validation', () {
    expect(validateInput(const VideoInput.demo('A'), CaptureConfig.twoView), isEmpty);
  });
}
