import 'dart:math' as math;

import 'pose_run.dart';

/// floor(x + 0.5), as `extraction.round_half_up` (D-019 b).
int roundHalfUp(double x) => (x + 0.5).floor();

/// Timestamp passed to detectForVideo, as `extraction.timestamp_ms`.
int timestampMs(int frame, double fps) => roundHalfUp(frame * 1000.0 / fps);

/// Frame index of a frame shown at [seconds], as `extraction.frame_of_time`
/// (extraction.py applies the same rounding to CAP_PROP_POS_MSEC).
int frameOfTime(double seconds, double fps) => roundHalfUp(seconds * fps);

/// Size of the image fed to the model: short edge = [target], aspect kept
/// (D-019 d). Unchanged when the short edge already equals [target], which is
/// the only case Python implements (`assert_short_edge`).
({int width, int height}) resizeToShortEdge(int width, int height, int target) {
  final short = math.min(width, height);
  if (short == target) return (width: width, height: height);
  final scale = target / short;
  return width <= height
      ? (width: target, height: roundHalfUp(height * scale))
      : (width: roundHalfUp(width * scale), height: target);
}

/// Checks each decoded frame against the container's frame list (D-019 a).
///
/// The next frame must be the next expected one. A repeat of the frame just
/// seen is ignored (nothing is lost). Anything else fails the run.
class FrameTracker {
  FrameTracker(this.expected, this.fps);

  final List<int> expected;
  final double fps;
  int _next = 0;
  int? _last;

  /// The frame index of a newly decoded frame at [seconds], or null for a repeat.
  int? observe(double seconds) {
    final frame = frameOfTime(seconds, fps);
    if (frame == _last) return null;
    if (_next < expected.length && frame == expected[_next]) {
      _next++;
      return _last = frame;
    }
    if (_next < expected.length && frame > expected[_next] && expected.contains(frame)) {
      throw PoseFailure(PoseFailureReason.droppedFrame, 'frame ${expected[_next]} skipped (got $frame)');
    }
    throw PoseFailure(
      PoseFailureReason.unexpectedFrame,
      'frame $frame at ${seconds}s, expected ${_next < expected.length ? expected[_next] : 'end'}',
    );
  }

  /// Call when the decoder is flushed: every expected frame must have been seen.
  void finish() {
    if (_next < expected.length) {
      throw PoseFailure(
        PoseFailureReason.droppedFrame,
        'frame ${expected[_next]} never decoded (${expected.length - _next} missing at the end)',
      );
    }
  }
}
