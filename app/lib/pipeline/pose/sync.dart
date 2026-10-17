/// Two-view clip synchronisation (D-023 c). New in the app: OpenCap's cameras
/// share one frame axis, so Python has no counterpart and there is no oracle;
/// the method is measured in ml/spikes/2026-10-17-two-view-sync/.
///
/// Input: each view preprocessed on its own full clip (preprocess.dart).
/// Tracks: image y (normalised, y DOWN in both views, so no sign flip; Pearson
/// r ignores offset and scale, so camera height and distance don't matter) of
/// landmarks gated in BOTH views,
/// the same landmark in both: near ankle, near foot index, near knee, near
/// hip, mid-shoulder. Vertical motion is shared across views; horizontal isn't.
///
/// Convention: lateral frame j shows the instant of frontal frame j + lag
/// (lag > 0 = the lateral camera started later). Integer frames only.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../config.dart';
import '../kinematics/sources.dart' show bp, sideWord;
import 'browser.dart';
import 'preprocess.dart';

const syncTooFewTracks = 'SYNC_TOO_FEW_TRACKS';
const syncLagsDisagree = 'SYNC_LAGS_DISAGREE';
const syncFpsMismatch = 'SYNC_FPS_MISMATCH';

/// Gap code for frontal frames the aligned lateral clip doesn't cover; the
/// inclusion rule turns it into LANDING_SYNC_NO_OVERLAP over the landing.
const syncNoOverlap = 'SYNC_NO_OVERLAP';

/// Track name -> landmarks averaged into it, for the participant's [nearSide]
/// ('left' | 'right') facing the lateral camera.
Map<String, List<int>> syncTracks(String nearSide) {
  final s = sideWord[nearSide]!;
  return {
    'ankle': [bp['ankle']![s]!],
    'foot_index': [bp['foot_index']![s]!],
    'knee': [bp['knee']![s]!],
    'hip': [bp['hip']![s]!],
    'shoulder_mid': [bp['shoulder']!['L']!, bp['shoulder']!['R']!],
  };
}

/// Image y of one track per frame: mean of its landmarks; NaN where any is.
Float64List trackY(Preprocessed p, List<int> landmarks) => Float64List.fromList([
  for (final r in p.coords) landmarks.map((i) => r[lmCol(i, 1)]).reduce((a, b) => a + b) / landmarks.length,
]);

class SyncResult {
  const SyncResult({required this.lag, required this.perTrackLags, required this.iqr, required this.reason});

  /// Null iff unresolved.
  final int? lag;

  /// Each track's lag; null = the track did not vote.
  final Map<String, int?> perTrackLags;

  /// IQR of the votes, frames (NaN with fewer than 2 votes).
  final double iqr;

  /// Null when resolved; else syncTooFewTracks / syncLagsDisagree / syncFpsMismatch.
  final String? reason;

  bool get resolved => reason == null;
}

/// Pearson r of frontal[i] vs lateral[i - lag] over the pairs where both are
/// finite; NaN below [minOverlap] pairs or with zero variance on either side.
double laggedPearson(Float64List f, Float64List l, int lag, int minOverlap) {
  final lo = math.max(0, lag);
  final hi = math.min(f.length, l.length + lag);
  var n = 0;
  var sf = 0.0;
  var sl = 0.0;
  for (var i = lo; i < hi; i++) {
    final a = f[i];
    final b = l[i - lag];
    if (a.isFinite && b.isFinite) {
      n++;
      sf += a;
      sl += b;
    }
  }
  if (n < minOverlap) return double.nan;
  final mf = sf / n;
  final ml = sl / n;
  var cov = 0.0;
  var vf = 0.0;
  var vl = 0.0;
  for (var i = lo; i < hi; i++) {
    final a = f[i];
    final b = l[i - lag];
    if (a.isFinite && b.isFinite) {
      cov += (a - mf) * (b - ml);
      vf += (a - mf) * (a - mf);
      vl += (b - ml) * (b - ml);
    }
  }
  if (vf == 0 || vl == 0) return double.nan;
  return cov / math.sqrt(vf * vl);
}

/// One track's lag: the first L in [-maxLag, maxLag] with the highest r, or
/// null (no vote) when no lag has a defined r, the peak r < [minR], or the
/// peak is on the search edge (the true lag may lie beyond it).
int? trackLag(Float64List f, Float64List l, int maxLag, int minOverlap, double minR) {
  int? best;
  var bestR = double.negativeInfinity;
  for (var lag = -maxLag; lag <= maxLag; lag++) {
    final r = laggedPearson(f, l, lag, minOverlap);
    if (r > bestR) {
      bestR = r;
      best = lag;
    }
  }
  if (best == null || bestR < minR || best.abs() == maxLag) return null;
  return best;
}

/// numpy.percentile's default (linear) quantile of sorted values.
double _quantile(List<int> sorted, double q) {
  final pos = (sorted.length - 1) * q;
  final lo = pos.floor();
  final hi = pos.ceil();
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo);
}

/// The lag between the two views (D-023 c), or the reason it is unresolved.
SyncResult estimateLag(
  Preprocessed frontal,
  Preprocessed lateral,
  String nearSide,
  double fpsFrontal,
  double fpsLateral,
  SyncConfig cfg,
) {
  if (SyncConfig.differ(fpsFrontal, fpsLateral, cfg.fpsRelTolerance)) {
    return const SyncResult(lag: null, perTrackLags: {}, iqr: double.nan, reason: syncFpsMismatch);
  }
  final maxLag = (cfg.maxLagS * fpsFrontal).round();
  final minOverlap = (cfg.minOverlapS * fpsFrontal).round();
  final per = {
    for (final MapEntry(key: name, value: lms) in syncTracks(nearSide).entries)
      name: trackLag(trackY(frontal, lms), trackY(lateral, lms), maxLag, minOverlap, cfg.minTrackR),
  };
  final votes = per.values.whereType<int>().toList()..sort();
  final iqr = votes.length < 2 ? double.nan : _quantile(votes, 0.75) - _quantile(votes, 0.25);
  if (votes.length < cfg.minTracks) {
    return SyncResult(lag: null, perTrackLags: per, iqr: iqr, reason: syncTooFewTracks);
  }
  if (iqr > cfg.resolvedIqrFrames) {
    return SyncResult(lag: null, perTrackLags: per, iqr: iqr, reason: syncLagsDisagree);
  }
  // Low median: always a whole frame, never a guess between two.
  return SyncResult(lag: votes[(votes.length - 1) ~/ 2], perTrackLags: per, iqr: iqr, reason: null);
}

/// The lateral view moved onto the frontal's frame axis ([frontalFrames]):
/// row i = lateral row i - lag. Rows the lateral doesn't have are NaN, fail
/// the gate and are recorded as [syncNoOverlap] gaps; the lateral's own gaps
/// move by +lag and are clipped to the axis. The frontal is never changed.
Preprocessed alignLateral(Preprocessed lateral, int lag, List<int> frontalFrames) {
  final n = frontalFrames.length;
  final cols = lateral.coords.isEmpty ? coordinateCount : lateral.coords[0].length;
  bool has(int i) => i - lag >= 0 && i - lag < lateral.length;
  final gaps = <Gap>[
    for (final g in lateral.gaps)
      if (g.end + lag >= 0 && g.start + lag < n)
        Gap(g.code, math.max(0, g.start + lag), math.min(n - 1, g.end + lag)),
  ];
  final headEnd = math.min(lag, n) - 1;
  if (headEnd >= 0) gaps.add(Gap(syncNoOverlap, 0, headEnd));
  final tailStart = math.max(0, lateral.length + lag);
  if (tailStart < n && tailStart > headEnd) gaps.add(Gap(syncNoOverlap, tailStart, n - 1));
  gaps.sort((a, b) => a.start.compareTo(b.start)); // List.sort is not stable; starts never tie here
  return Preprocessed(
    frame: List.of(frontalFrames),
    gatePass: [for (var i = 0; i < n; i++) has(i) && lateral.gatePass[i - lag]],
    filled: [for (var i = 0; i < n; i++) has(i) && lateral.filled[i - lag]],
    coords: [
      for (var i = 0; i < n; i++)
        has(i) ? lateral.coords[i - lag] : (Float64List(cols)..fillRange(0, cols, double.nan)),
    ],
    gaps: gaps,
  );
}
