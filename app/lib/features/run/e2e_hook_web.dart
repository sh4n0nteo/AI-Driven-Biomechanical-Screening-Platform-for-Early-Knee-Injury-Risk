import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../domain/domain.dart';
import 'run_controller.dart';

/// JSON has no NaN: a value the pipeline could not measure becomes null.
double? _n(double? v) => v == null || v.isNaN ? null : v;

List<double?> _pose(LandmarkSequence s) => [
  for (final f in s.frames)
    for (final l in f.landmarks) ...[_n(l.x), _n(l.y), _n(l.z), _n(l.visibility)],
];

void publish(RunState state) {
  final r = state.result;
  final t = r?.trace;
  final payload = <String, Object?>{
    'phase': state.phase.name,
    'failedStage': state.failedStage?.name,
    'error': state.error?.toString(),
    if (r != null)
      'result': {
        'state': r.state.name,
        'config': r.config.name,
        'isDemo': r.provenance.isDemo,
        'code': r.quality.code,
        'detail': r.quality.detail,
        'estimate': r.score.estimate,
        'rawEstimate': r.score.rawEstimate,
        'lower': r.score.lower,
        'upper': r.score.upper,
        'delegate': r.provenance.delegate.delegate.wire,
        'fallback': r.provenance.delegate.fallback?.name,
        'modelSha256': r.provenance.modelSha256,
        'stageMs': {for (final s in r.timings) s.stage.name: s.ms},
        'items': {for (final i in r.explanation?.less.items ?? const <LessItemResult>[]) '${i.item.number}': i.points},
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
      },
  };
  web.window.setProperty('__aclE2E'.toJS, payload.jsify());
}
