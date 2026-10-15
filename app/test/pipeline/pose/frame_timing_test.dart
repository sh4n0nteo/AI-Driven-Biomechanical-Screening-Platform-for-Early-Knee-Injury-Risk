import 'package:acl_screening/pipeline/pose/frame_timing.dart';
import 'package:acl_screening/pipeline/pose/pose_run.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher fails(PoseFailureReason r) => throwsA(isA<PoseFailure>().having((f) => f.reason, 'reason', r));

void main() {
  group('pts -> frame -> timestamp (as extraction.py)', () {
    test('timestamp_ms = floor(frame * 1000 / fps + 0.5)', () {
      // Values of aclscreen.pose.extraction.timestamp_ms(i, 60.0).
      const expected = {0: 0, 1: 17, 2: 33, 3: 50, 5: 83, 6: 100, 165: 2750, 166: 2767};
      expected.forEach((frame, ms) => expect(timestampMs(frame, 60), ms, reason: 'frame $frame'));
    });

    test('exact halves round up, not to even (Python round() would give 2)', () {
      expect(timestampMs(1, 400), 3); // 2.5 ms
      expect(roundHalfUp(0.5), 1);
      expect(roundHalfUp(2.5), 3);
    });

    test('frame of a time is the nearest frame (extraction.frame_of_time)', () {
      expect(frameOfTime(5 / 60, 60), 5);
      expect(frameOfTime(83333 / 1e6, 60), 5); // a chunk timestamp in whole microseconds
      expect(frameOfTime(0.0915, 60), 5); // 5.49 frames
      expect(frameOfTime(0.0925, 60), 6); // 5.55 frames
    });
  });

  group('FrameTracker', () {
    // OpenCap clip with k = 4: no packets at pts 1..4.
    const expected = [0, 5, 6, 7];
    double t(int frame) => frame / 60;

    test('skipped container pts are not dropped frames', () {
      final tracker = FrameTracker(expected, 60);
      expect([for (final f in expected) tracker.observe(t(f))], expected);
      tracker.finish();
    });

    test('a frame the container has but the decoder skipped fails the run', () {
      final tracker = FrameTracker(expected, 60)..observe(t(0));
      expect(() => tracker.observe(t(6)), fails(PoseFailureReason.droppedFrame));
    });

    test('a frame outside the container list fails the run', () {
      final tracker = FrameTracker(expected, 60)..observe(t(0));
      expect(() => tracker.observe(t(3)), fails(PoseFailureReason.unexpectedFrame));
    });

    test('a frame after the last expected one fails the run', () {
      final tracker = FrameTracker(expected, 60);
      for (final f in expected) {
        tracker.observe(t(f));
      }
      expect(() => tracker.observe(t(8)), fails(PoseFailureReason.unexpectedFrame));
    });

    test('a repeat of the frame just seen is ignored', () {
      final tracker = FrameTracker(expected, 60)..observe(t(0));
      expect(tracker.observe(t(0)), isNull);
      expect(tracker.observe(t(5)), 5);
    });

    test('frames missing at the end fail on finish', () {
      final tracker = FrameTracker(expected, 60)
        ..observe(t(0))
        ..observe(t(5));
      expect(tracker.finish, fails(PoseFailureReason.droppedFrame));
    });
  });

  group('resizeToShortEdge', () {
    test('already at the target: unchanged (the only case Python implements)', () {
      expect(resizeToShortEdge(720, 1280, 720), (width: 720, height: 1280));
    });

    test('portrait and landscape keep their aspect', () {
      expect(resizeToShortEdge(1080, 1920, 720), (width: 720, height: 1280));
      expect(resizeToShortEdge(1920, 1080, 720), (width: 1280, height: 720));
    });

    test('upscale and rounding (half up)', () {
      expect(resizeToShortEdge(480, 640, 720), (width: 720, height: 960));
      expect(resizeToShortEdge(1000, 1001, 720), (width: 720, height: 721)); // 720.72
      expect(resizeToShortEdge(1000, 1500, 720), (width: 720, height: 1080));
    });
  });
}
