/// Port of ml/src/aclscreen/pose/preprocess.py (Stage B): raw landmarks ->
/// gated, gap-filled, low-pass filtered landmarks. Order gate -> fill -> filter.
///
/// 1. Gate. A frame passes if EVERY landmark of the view's set has visibility
///    >= VISIBILITY_GATE (weakest landmark decides, D-006; per-view set, D-009).
///    NaN visibility (no image, no pose) fails. A failing frame loses all its
///    coordinates.
/// 2. Fill. A run of failing frames with <= MAX_GAP_FRAMES frames and valid
///    frames on both sides is filled from one cubic spline per coordinate
///    through ALL gate-passing frames (scipy CubicSpline, not-a-knot).
///    Otherwise it is reported: `GAP_GT_<MAX_GAP_FRAMES>` or GAP_AT_EDGE.
/// 3. Filter. Each maximal NaN-free run is filtered on its own
///    (kinematics/filtering.dart); a run of <= padlen frames becomes NaN with
///    RUN_LE_PADLEN.
library;

import 'dart:typed_data';

import '../config.dart';
import '../kinematics/filtering.dart';
import '../scipy.dart';
import 'browser.dart';

const gapAtEdge = 'GAP_AT_EDGE';
const runLePadlen = 'RUN_LE_PADLEN';
String gapTooLong(PipelineConfig cfg) => 'GAP_GT_${cfg.maxGapFrames}';

class Gap {
  const Gap(this.code, this.start, this.end);

  final String code;

  /// First frame (inclusive).
  final int start;

  /// Last frame (inclusive).
  final int end;

  int get length => end - start + 1;
}

/// True where a frame passes: min visibility over [landmarks] >= threshold.
/// NaN >= threshold is false, so a NaN anywhere fails the frame.
List<bool> gate(List<Float64List> visibility, List<int> landmarks, double threshold) => [
  for (final v in visibility) landmarks.every((i) => v[i] >= threshold),
];

/// (start, end) inclusive of every maximal run of false in mask.
List<(int, int)> falseRuns(List<bool> mask) {
  final out = <(int, int)>[];
  int? start;
  for (var i = 0; i <= mask.length; i++) {
    final isFalse = i < mask.length && !mask[i];
    if (isFalse) {
      start ??= i;
    } else if (start != null) {
      out.add((start, i - 1));
      start = null;
    }
  }
  return out;
}

/// Blank frames where ok is false, then spline-fill the short interior gaps.
/// Returns (filled x, mask of filled frames, unfilled gaps).
(List<Float64List>, List<bool>, List<Gap>) fillGaps(List<Float64List> x, List<bool> ok, PipelineConfig cfg) {
  final n = x.length;
  final cols = n == 0 ? 0 : x[0].length;
  final out = [
    for (var i = 0; i < n; i++)
      ok[i] ? Float64List.fromList(x[i]) : (Float64List(cols)..fillRange(0, cols, double.nan)),
  ];
  final filled = List<bool>.filled(n, false);
  final gaps = <Gap>[];
  for (final (s, e) in falseRuns(ok)) {
    if (e - s + 1 > cfg.maxGapFrames) {
      gaps.add(Gap(gapTooLong(cfg), s, e));
    } else if (s == 0 || e == n - 1) {
      gaps.add(Gap(gapAtEdge, s, e));
    } else {
      for (var i = s; i <= e; i++) {
        filled[i] = true;
      }
    }
  }
  if (filled.contains(true)) {
    final t = [
      for (var i = 0; i < n; i++)
        if (ok[i]) i.toDouble(),
    ];
    final spline = CubicSpline(t, [
      for (var i = 0; i < n; i++)
        if (ok[i]) out[i],
    ]);
    for (var i = 0; i < n; i++) {
      if (filled[i]) out[i] = spline(i.toDouble());
    }
  }
  return (out, filled, gaps);
}

/// Low-pass each maximal run of all-finite rows separately; too-short runs -> NaN.
(List<Float64List>, List<Gap>) filterRuns(List<Float64List> x, double fsHz, PipelineConfig cfg) {
  final cols = x.isEmpty ? 0 : x[0].length;
  final out = List.generate(x.length, (_) => Float64List(cols)..fillRange(0, cols, double.nan));
  final short = <Gap>[];
  final finite = [for (final r in x) r.every((v) => v.isFinite)];
  for (final (s, e) in falseRuns([for (final f in finite) !f])) {
    if (e - s + 1 > cfg.butterworthPadlen) {
      final y = lowpassFiltfilt(x.sublist(s, e + 1), fsHz, cfg);
      for (var i = s; i <= e; i++) {
        out[i] = y[i - s];
      }
    } else {
      short.add(Gap(runLePadlen, s, e));
    }
  }
  return (out, short);
}

/// One camera after gate + fill + filter, on the raw pts axis (Python's
/// filtered table: frame, gate_pass, filled, coordinates; gaps alongside).
class Preprocessed {
  Preprocessed({
    required this.frame,
    required this.gatePass,
    required this.filled,
    required this.coords,
    required this.gaps,
  });

  final List<int> frame;
  final List<bool> gatePass;
  final List<bool> filled;
  final List<Float64List> coords;

  /// Unfilled gaps and unfilterable runs, in frame order.
  final List<Gap> gaps;

  int get length => frame.length;
}

/// Gate -> fill -> filter on one camera. [landmarks] = cfg.gateLandmarks(role,
/// nearSide), the per-view gate (D-009). Python: preprocess_raw.
Preprocessed preprocess(RawLandmarks raw, List<int> landmarks, PipelineConfig cfg) {
  final ok = gate(raw.visibility, landmarks, cfg.visibilityGate);
  final (filledX, filled, gaps) = fillGaps(raw.coords, ok, cfg);
  final (out, short) = filterRuns(filledX, raw.fps, cfg);
  // Python: sorted(gaps + short, key=start), a stable sort.
  final all = [...gaps, ...short];
  final order = List.generate(all.length, (i) => i)
    ..sort((a, b) {
      final c = all[a].start.compareTo(all[b].start);
      return c != 0 ? c : a.compareTo(b);
    });
  return Preprocessed(
    frame: raw.frame,
    gatePass: ok,
    filled: filled,
    coords: out,
    gaps: [for (final i in order) all[i]],
  );
}
