import '../../domain/domain.dart';

/// JSON has no NaN: a value the pipeline could not measure becomes null.
double? _n(double? v) => v == null || v.isNaN ? null : v;

List<double?> _pose(LandmarkSequence s) => [
  for (final f in s.frames)
    for (final l in f.landmarks) ...[_n(l.x), _n(l.y), _n(l.z), _n(l.visibility)],
];

/// A result as the e2e harness reads it (`window.__aclE2E.result`, tool/e2e_parity.mjs):
/// the outcome, the trace and every landmark. Pure Dart, so tests compare the same JSON.
Map<String, Object?> e2eResultPayload(ScreeningResult r) {
  final t = r.trace;
  return {
    'state': r.state.name,
    'config': r.config.name,
    'isDemo': r.provenance.isDemo,
    'code': r.quality.code,
    'detail': r.quality.detail,
    'estimate': r.score.estimate,
    'rawEstimate': r.score.rawEstimate,
    'adjustedChecklist': r.adjustedChecklist,
    'reviewSuggested': r.reviewSuggested,
    'lower': r.score.lower,
    'upper': r.score.upper,
    'delegate': r.provenance.delegate.delegate.wire,
    'fallback': r.provenance.delegate.fallback?.name,
    'modelSha256': r.provenance.modelSha256,
    'stageMs': {for (final s in r.timings) s.stage.name: s.ms},
    'items': {
      for (final i in r.explanation?.less.items ?? const <LessItemResult>[]) '${i.item.number}': i.points,
    },
    if (t != null) ...{
      'syncLag': t.syncLag,
      'syncTrackLags': t.syncTrackLags,
      // The trial's landing events, for locating a cross-browser difference (D-030 NFR10).
      'events': r.events == null ? null : {'ic': r.events!.icFrame, 'kfmax': r.events!.kfmaxFrame},
      'portItems': {for (final e in (t.items ?? const <int, int?>{}).entries) '${e.key}': e.value},
      'featureRow': {for (final e in (t.featureRow ?? const <String, double>{}).entries) e.key: _n(e.value)},
      'leaves': t.leaves,
    },
    'frames': r.pose.frameCount,
    'poseFrontal': _pose(r.pose.frontal),
    if (r.pose.sagittal != null) 'poseSagittal': _pose(r.pose.sagittal!),
  };
}
