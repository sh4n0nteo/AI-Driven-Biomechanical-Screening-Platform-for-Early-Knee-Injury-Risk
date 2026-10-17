/// Port of ml/src/aclscreen/pose/browser.py: the browser's pose output
/// ([PoseRun], what BrowserPoseEstimator returns) on the raw landmark frame
/// axis of extraction.py.
///
/// One row per frame index 0..nFrames-1 (container pts). Frames the container
/// has no packet for (OpenCap's pts 1..k) and frames without a pose are NaN,
/// exactly as Python's decoded = False / detected = False rows. Conventions as
/// extraction.py: normalised x, y with image y DOWN; MediaPipe's anatomical
/// indices (odd = participant's left); world metres, hip-centred, y down.
library;

import 'dart:typed_data';

import 'pose_run.dart';

/// extraction.coordinate_columns(): the 33 image landmarks x, y, z, then the
/// 33 world landmarks x, y, z.
const coordinateCount = 2 * landmarkCount * 3;

/// Column of landmark i's image coordinate f (0 = x, 1 = y, 2 = z).
int lmCol(int i, int f) => i * 3 + f;

/// Column of landmark i's world coordinate f.
int wlmCol(int i, int f) => landmarkCount * 3 + i * 3 + f;

/// Raw landmarks of one camera on the pts axis (extraction.raw_columns(),
/// positions and visibility; presence is not used by any stage).
class RawLandmarks {
  RawLandmarks({
    required this.frame,
    required this.coords,
    required this.visibility,
    required this.fps,
    required this.width,
    required this.height,
  });

  final List<int> frame;

  /// Row per frame, [coordinateCount] columns.
  final List<Float64List> coords;

  /// Row per frame, [landmarkCount] columns.
  final List<Float64List> visibility;
  final double fps;
  final int width;
  final int height;

  int get length => frame.length;
}

/// Browser result -> raw landmark rows 0..nFrames-1. [nFrames] is the
/// container's frame count (Python: opencap_videos.csv n_frames); it defaults
/// to the last decoded frame + 1. Rows past the last decoded frame only add a
/// trailing gap; they change no angle, event or feature.
RawLandmarks rawFromBrowser(PoseRun run, [int? nFrames]) {
  final n = nFrames ?? (run.length == 0 ? 0 : run.frames.last + 1);
  final frames = run.frames;
  if (run.length == 0 || frames[0] < 0 || frames.last >= n) {
    throw ArgumentError('frame indices not strictly increasing within 0..${n - 1}');
  }
  for (var j = 1; j < frames.length; j++) {
    if (frames[j] <= frames[j - 1]) {
      throw ArgumentError('frame indices not strictly increasing within 0..${n - 1}');
    }
  }
  final coords = List.generate(
    n,
    (_) => Float64List(coordinateCount)..fillRange(0, coordinateCount, double.nan),
  );
  final vis = List.generate(n, (_) => Float64List(landmarkCount)..fillRange(0, landmarkCount, double.nan));
  for (var j = 0; j < frames.length; j++) {
    // As extraction.py: a frame without a pose carries NaN, whatever the browser sent.
    if (!run.detected[j]) continue;
    final row = coords[frames[j]];
    final v = vis[frames[j]];
    for (var i = 0; i < landmarkCount; i++) {
      final lm = (j * landmarkCount + i) * landmarkFields;
      final wl = (j * landmarkCount + i) * worldFields;
      for (var f = 0; f < 3; f++) {
        row[lmCol(i, f)] = run.landmarks[lm + f];
        row[wlmCol(i, f)] = run.world[wl + f];
      }
      v[i] = run.landmarks[lm + 3];
    }
  }
  return RawLandmarks(
    frame: List.generate(n, (i) => i),
    coords: coords,
    visibility: vis,
    fps: run.fps,
    width: run.width,
    height: run.height,
  );
}
