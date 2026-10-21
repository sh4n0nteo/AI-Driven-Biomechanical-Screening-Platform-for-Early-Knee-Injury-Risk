/// Port of ml/src/aclscreen/events/detect.py, the IC spec only: the impact
/// detector within the D-010 descent window (D-004 verdict) and KFmax. The
/// other two D-004 candidates (cp1_velocity, app_port) are not on the model's
/// path and are not ported.
///
/// Sign convention: vertical HEIGHT, UP positive. Video height = -(image y in
/// pixels), because image y increases DOWNWARD (sources.ankleHeightImage), so
/// downward velocity is NEGATIVE.
///
/// v(t) = [h(t + dt) - h(t - dt)] / (2 dt): NaN at the first and last frame and
/// next to missing data. NaN comparisons are false, so nothing is accepted
/// across missing data. Failures return a reason code instead of a frame.
///
/// D-032 (rule 'd032', the default) adds two conditions to the descent: the
/// ankle must fall at least MIN_DESCENT_DROP_LEG_FRACTION leg lengths (the
/// leg's hip-to-ankle image length at the descent's first valid frame), else
/// NO_DESCENT; and no frame from the first valid frame to the window's end may
/// be missing (an unfilled gap), else DESCENT_GAP. Rule 'd010' is the previous
/// descent, as in the Python reference; nothing in the app uses it.
library;

import 'dart:typed_data';

import '../config.dart';

const noDescent = 'NO_DESCENT';
const descentGap = 'DESCENT_GAP';
const descentRules = ['d010', 'd032'];
const noIc = 'NO_IC';
const noKfmaxInWindow = 'NO_KFMAX_IN_WINDOW';

class Event {
  const Event(this.frame, [this.reason]);

  final int? frame;

  /// Set iff frame is null.
  final String? reason;

  bool get ok => frame != null;
}

class Descent {
  const Descent(this.start, this.midpoint, this.peakDown, this.end);

  /// First valid frame.
  final int start;

  /// First frame at or below the midpoint height.
  final int midpoint;

  /// Frame of most negative velocity in [start, end].
  final int peakDown;

  /// First frame after `midpoint` with v >= 0 (window end, inclusive).
  final int end;
}

/// CP1's central difference, units per second; NaN at both ends.
Float64List centralVelocity(Float64List h, double fps) {
  final v = Float64List(h.length)..fillRange(0, h.length, double.nan);
  for (var i = 1; i < h.length - 1; i++) {
    v[i] = (h[i + 1] - h[i - 1]) * fps / 2.0;
  }
  return v;
}

/// First index of the smallest non-NaN value (np.nanargmin); -1 if all NaN.
int _nanArgMin(Float64List x, int from, int to) {
  var best = -1;
  for (var i = from; i <= to; i++) {
    if (x[i].isNaN) continue;
    if (best < 0 || x[i] < x[best]) best = i;
  }
  return best;
}

/// First index of the largest non-NaN value (np.nanargmax); -1 if all NaN.
int _nanArgMax(Float64List x, int from, int to) {
  var best = -1;
  for (var i = from; i <= to; i++) {
    if (x[i].isNaN) continue;
    if (best < 0 || x[i] > x[best]) best = i;
  }
  return best;
}

/// The drop's descent window (D-010, plus D-032 under rule 'd032'), or a
/// reason code. [leg]: hip-to-ankle length per frame, same units as [h].
(Descent?, String?) descentWindow(
  Float64List h,
  double fps,
  PipelineConfig cfg, {
  Float64List? leg,
  String rule = 'd032',
}) {
  if (!descentRules.contains(rule)) throw ArgumentError('rule must be one of $descentRules, got $rule');
  if (rule == 'd032' && leg == null) throw ArgumentError('rule d032 needs the leg length per frame (D-032)');
  var start = -1;
  for (var i = 0; i < h.length; i++) {
    if (h[i].isFinite) {
      start = i;
      break;
    }
  }
  if (start < 0) return (null, noDescent);
  final h0 = h[start];
  final low = h[_nanArgMin(h, 0, h.length - 1)];
  if (!(h0 > low)) return (null, noDescent);
  // NaN leg length fails the comparison: no descent.
  if (rule == 'd032' && !(h0 - low >= cfg.minDescentDropLegFraction * leg![start])) return (null, noDescent);
  final midLevel = h0 - cfg.icDescentMidpointFraction * (h0 - low);
  var mid = -1;
  for (var i = 0; i < h.length; i++) {
    if (h[i] <= midLevel) {
      mid = i;
      break;
    }
  }
  if (mid < 0) return (null, noDescent);
  final v = centralVelocity(h, fps);
  var end = -1;
  for (var i = mid; i < v.length; i++) {
    if (v[i] >= 0) {
      end = i;
      break;
    }
  }
  if (end < 0) return (null, noDescent);
  if (rule == 'd032') {
    for (var i = start; i <= end; i++) {
      if (!h[i].isFinite) return (null, descentGap);
    }
  }
  final peak = _nanArgMin(v, start, end);
  if (peak < 0) return (null, noDescent);
  return (Descent(start, mid, peak, end), null);
}

/// Peak upward acceleration within [peakDown, end] of the descent (D-004 iii).
Event impact(Float64List h, double fps, PipelineConfig cfg, {Float64List? leg, String rule = 'd032'}) {
  final (d, reason) = descentWindow(h, fps, cfg, leg: leg, rule: rule);
  if (d == null) return Event(null, reason);
  final a = centralVelocity(centralVelocity(h, fps), fps);
  final peak = _nanArgMax(a, d.peakDown, d.end);
  if (peak < 0) return const Event(null, noIc);
  return Event(peak);
}

/// Frame of maximum knee flexion within KFMAX_WINDOW_MS after IC (inclusive of
/// IC; the window in frames is rounded half away from zero, Dart's round()).
/// NaN frames are skipped; no finite flexion gives NO_KFMAX_IN_WINDOW.
Event kfmax(Float64List flexion, int ic, double fps, PipelineConfig cfg) {
  final w = (cfg.kfmaxWindowMs / 1000.0 * fps).round();
  final last = flexion.length - 1;
  final end = ic + w < last ? ic + w : last;
  if (ic < 0) return const Event(null, noKfmaxInWindow);
  final peak = _nanArgMax(flexion, ic, end);
  if (peak < 0) return const Event(null, noKfmaxInWindow);
  return Event(peak);
}
