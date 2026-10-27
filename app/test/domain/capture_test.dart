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

  group('above 60 fps (D-034: decimated to POSE_TARGET_FPS = 60)', () {
    test('whole multiples of 60 are analysed at 60 fps by keeping every n-th frame', () {
      for (final (fps, n) in [(60.0, 1), (59.94, 1), (30.0, 1), (120.0, 2), (119.88, 2), (240.0, 4), (239.76, 4)]) {
        final c = _clip(fps: fps);
        expect(c.decimation, n, reason: '$fps');
        expect(c.analysisFps, fps / n, reason: '$fps');
      }
      expect(validateClip(_clip(fps: 240)), isEmpty); // analysed at 60: no below-60 warning
    });

    test('any other rate above 60 is refused with its own message', () {
      for (final fps in [61.0, 75.0, 90.0, 100.0, 150.0, 180.5]) {
        final issues = validateClip(_clip(fps: fps));
        expect(_codes(issues), {ValidationCode.frameRateNotMultiple}, reason: '$fps');
        expect(hasBlockingIssues(issues), isTrue);
      }
    });
  });

  test('metadata not yet read does not block', () {
    expect(validateClip(_clip(seconds: null, w: null, h: null, fps: null)), isEmpty);
  });

  test('two-view capture requires a side clip', () {
    final issues = validateInput(
      VideoInput(frontal: _clip(), sideCamera: ParticipantSide.right),
      CaptureConfig.twoView,
    );
    expect(_codes(issues), {ValidationCode.missingSideView});
    expect(validateInput(VideoInput(frontal: _clip()), CaptureConfig.singleViewFrontal), isEmpty);
  });

  group('two-view contract (D-023)', () {
    VideoInput pair({
      ParticipantSide? side = ParticipantSide.left,
      double? fpsL = 60,
      int wL = 1080,
      int hL = 1920,
    }) => VideoInput(
      frontal: _clip(),
      sagittal: _clip(view: CameraView.sagittal, fps: fpsL, w: wL, h: hL),
      sideCamera: side,
    );
    Set<ValidationCode> two(VideoInput i) => _codes(validateInput(i, CaptureConfig.twoView));

    test('a matched pair with a side passes', () => expect(two(pair()), isEmpty));

    test('the side camera side is required and blocking', () {
      final issues = validateInput(pair(side: null), CaptureConfig.twoView);
      expect(_codes(issues), {ValidationCode.missingSideCameraSide});
      expect(hasBlockingIssues(issues), isTrue);
    });

    test('frame rates must match within SYNC_FPS_REL_TOLERANCE (0.2 %)', () {
      // 30 and 50 fps also carry the per-clip "below 60 fps" warning.
      expect(two(pair(fpsL: 30)), contains(ValidationCode.frameRateMismatch));
      expect(two(pair(fpsL: 50)), contains(ValidationCode.frameRateMismatch));
      expect(two(pair(fpsL: 59.94)), isNot(contains(ValidationCode.frameRateMismatch))); // 0.1 %
      expect(two(pair(fpsL: null)), isEmpty); // unknown: re-checked by the sync
      // D-034: the analysed rate is compared, so 240 + 60 fps is a pair (both 60), 240 + 30 is not.
      expect(two(pair(fpsL: 240)), isEmpty);
      expect(two(pair(fpsL: 120)), isEmpty);
      expect(two(VideoInput(
        frontal: _clip(fps: 240),
        sagittal: _clip(view: CameraView.sagittal, fps: 30),
        sideCamera: ParticipantSide.left,
      )), contains(ValidationCode.frameRateMismatch));
    });

    test('orientation (display aspect) must match within SYNC_ASPECT_REL_TOLERANCE (1 %)', () {
      expect(two(pair(wL: 1920, hL: 1080)), {ValidationCode.orientationMismatch});
      expect(two(pair(wL: 720, hL: 1280)), isEmpty); // same aspect, lower resolution
      expect(two(pair(wL: 1080, hL: 1916)), isEmpty); // 0.2 %
    });

    test('single view needs no side and checks no pair', () {
      expect(_codes(validateInput(pair(side: null, fpsL: 30), CaptureConfig.singleViewFrontal)), isEmpty);
    });
  });

  test('demo inputs skip validation', () {
    expect(validateInput(const VideoInput.demo('A'), CaptureConfig.twoView), isEmpty);
  });
}
