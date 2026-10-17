/// Port of the landing-window and inclusion part of
/// ml/src/aclscreen/kinematics/normalise.py (CP1 3.3.1 as amended by D-006,
/// D-009, D-014 §7). Time normalisation (`resample`) is not on the model's
/// path and is not ported.
///
/// Landing phase = trial IC (earliest foot) -> trial KFmax (latest leg). It
/// passes when no unfilled gap (GAP_GT_3, GAP_AT_EDGE) and no unfilterable run
/// (RUN_LE_PADLEN) overlaps it; otherwise the reason is LANDING_ + the first
/// overlapping gap's code.
library;

import '../pose/preprocess.dart';

const noEvents = 'NO_EVENTS';
const degenerateLandingWindow = 'DEGENERATE_LANDING_WINDOW';

/// (IC, KFmax) of the trial from per-side frames, or a reason code.
({(int, int)? window, String? reason}) landingWindow(Map<String, int?> ic, Map<String, int?> kfmax) {
  final ics = [for (final f in ic.values) ?f];
  final kfs = [for (final f in kfmax.values) ?f];
  if (ics.isEmpty || kfs.isEmpty) return (window: null, reason: noEvents);
  final start = ics.reduce((a, b) => b < a ? b : a);
  final end = kfs.reduce((a, b) => b > a ? b : a);
  if (end <= start) return (window: null, reason: degenerateLandingWindow);
  return (window: (start, end), reason: null);
}

/// null if the landing phase [start, end] passes; else the reason code.
String? inclusion(List<Gap> gaps, int start, int end) {
  final order = List.generate(gaps.length, (i) => i)
    ..sort((a, b) {
      final c = gaps[a].start.compareTo(gaps[b].start);
      return c != 0 ? c : a.compareTo(b);
    });
  for (final i in order) {
    final gp = gaps[i];
    if (gp.start <= end && gp.end >= start) return 'LANDING_${gp.code}';
  }
  return null;
}
