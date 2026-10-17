import 'dart:io';

import 'package:acl_screening/pipeline/config.dart';
import 'package:acl_screening/pipeline/features/build.dart';
import 'package:acl_screening/pipeline/pose/browser.dart';
import 'package:acl_screening/pipeline/pose/preprocess.dart';
import 'package:acl_screening/pipeline/pose/sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_io.dart';
import 'stages.dart';

/// OpenCap shift test for the two-view sync (D-023 e; local only, CI has no
/// data). Stored browser-GPU landmarks of all 54 two-view trials (the shipped
/// delegate; ml/spikes/2026-10-16-dart-parity/make_parity.py). For each shift
/// k, the start of the later-starting view is cropped by |k| frames (k > 0:
/// lateral, true lag +k; k < 0: frontal, true lag k), each view is
/// preprocessed on its own, the lag is estimated, the lateral is aligned and
/// the P7 pipeline runs; its two_view row is compared with the stored v1b-GPU
/// row.
///
///   cd app && ACLSCREEN_DATA_ROOT=... SYNC_SHIFT_CSV=path/to/shift_cases.csv \
///     flutter test test/pipeline/sync_shift_test.dart
///
/// Only the harness is asserted (positive controls). The pre-registered
/// criterion is reported, never asserted: bad results get reported.
const shifts = [-60, -30, -7, -1, 0, 1, 7, 30, 60];

RawLandmarks _crop(RawLandmarks r, int k) => RawLandmarks(
  frame: List.generate(r.length - k, (i) => i),
  coords: r.coords.sublist(k),
  visibility: r.visibility.sublist(k),
  fps: r.fps,
  width: r.width,
  height: r.height,
);

/// max |Δ| over features finite in both, and the number of features whose
/// NaN-ness differs; null row = excluded with DegenerateGeometryError.
({double maxDelta, int nanMismatch})? _compare(List<List<Object?>> want, Map<String, double>? got) {
  if (got == null) return null;
  var maxDelta = 0.0;
  var nanMismatch = 0;
  for (final c in want) {
    final w = num_(c[1]);
    final g = got[c[0]! as String];
    final wNan = w == null || w.isNaN;
    final gNan = g == null || g.isNaN;
    if (wNan != gNan) {
      nanMismatch++;
    } else if (!wNan) {
      final d = (w - g!).abs();
      if (d > maxDelta) maxDelta = d;
    }
  }
  return (maxDelta: maxDelta, nanMismatch: nanMismatch);
}

String _pct(int n, int of) => of == 0 ? '-' : '${(100 * n / of).toStringAsFixed(1)} %';

void main() {
  final root = Platform.environment['ACLSCREEN_DATA_ROOT'];
  final dir = root == null ? null : '$root/processed/pipeline_parity/browser_gpu';
  final skip = dir == null || !Directory(dir).existsSync()
      ? 'ACLSCREEN_DATA_ROOT not set or no browser_gpu pipeline_parity files (run make_parity.py)'
      : null;
  final cfg = loadPipelineConfig();
  final less = loadLessConfig();
  final sync = SyncConfig.current;

  test('OpenCap shift test (D-023 e)', () {
    final index = (readAny('$dir/index.json')! as List<Object?>).cast<String>();
    expect(index, hasLength(54));
    final rows = <Map<String, Object?>>[];
    var controlExact = 0;
    var controlChanged = 0;
    for (final name in index) {
      final doc = readJson('$dir/$name.json.gz');
      final input = doc['input']! as Map<String, Object?>;
      final n = input['n_frames']! as int;
      final nearSide = input['near_side']! as String;
      final width = (input['width']! as num).toDouble();
      final height = (input['height']! as num).toDouble();
      final frontal = rawFromBrowser(poseRunFromJson(input['frontal']! as Map<String, Object?>), n);
      final lateral = rawFromBrowser(poseRunFromJson(input['lateral']! as Map<String, Object?>), n);
      final stored = (doc['stored']! as Map<String, Object?>)['two_view']! as Map<String, Object?>;
      final want = (stored['feature_row']! as List<Object?>).cast<List<Object?>>();
      final events =
          ((doc['stages']! as Map<String, Object?>)['views']! as Map<String, Object?>)['two_view']!
              as Map<String, Object?>;
      final ics = [
        for (final s in ['L', 'R'])
          ((events['events']! as Map<String, Object?>)[s]! as Map<String, Object?>)['ic'] as int?,
      ].whereType<int>();
      final storedIc = ics.isEmpty ? null : ics.reduce((a, b) => a < b ? a : b);

      TrialResult run(Preprocessed f, Preprocessed l, int lag) => buildViews(
        frontal: f,
        lateral: alignLateral(l, lag, f.frame),
        nearSide: nearSide,
        width: width,
        height: height,
        fps: frontal.fps,
        cfg: cfg,
        less: less,
      );
      Preprocessed pre(RawLandmarks r, String role) => preprocess(
        r,
        role == 'frontal' ? cfg.gateLandmarks('frontal') : cfg.gateLandmarks('lateral', nearSide),
        cfg,
      );

      // Positive controls on k = 0: the forced true lag reproduces the stored
      // row (the harness is the parity path); a forced wrong lag changes it.
      final f0 = pre(frontal, 'frontal');
      final l0 = pre(lateral, 'lateral');
      final at0 = run(f0, l0, 0).views['two_view']!;
      final c0 = _compare(want, at0.featureRow);
      if (c0 != null && c0.maxDelta <= 1e-6 && c0.nanMismatch == 0 && at0.included == stored['included']) {
        controlExact++;
      }
      final c7 = _compare(want, run(f0, l0, 7).views['two_view']!.featureRow);
      if (c7 == null || c7.maxDelta > 1e-3 || c7.nanMismatch > 0) controlChanged++;

      for (final k in shifts) {
        final f = k < 0 ? pre(_crop(frontal, -k), 'frontal') : f0;
        final l = k > 0 ? pre(_crop(lateral, k), 'lateral') : l0;
        final r = estimateLag(f, l, nearSide, frontal.fps, lateral.fps, sync);
        final row = <String, Object?>{
          'trial': name,
          'shift': k,
          'true_lag': k,
          'recovered_lag': r.lag,
          'resolved': r.resolved,
          'reason': r.reason ?? '',
          'error': r.lag == null ? null : r.lag! - k,
          'iqr': r.iqr,
          'votes': r.perTrackLags.values.whereType<int>().length,
          'track_lags': r.perTrackLags.entries.map((e) => '${e.key}=${e.value ?? '-'}').join(' '),
          'stored_ic': storedIc,
          'edge_affected': storedIc == null ? null : k.abs() >= storedIc - 3 * cfg.butterworthPadlen,
          'stored_included': stored['included'],
        };
        if (r.resolved) {
          final v = run(f, l, r.lag!).views['two_view']!;
          final c = _compare(want, v.featureRow);
          // A frontal crop moves the frame axis: frames, not features, are
          // shifted; every feature is a time difference or an angle.
          row
            ..['included'] = v.included
            ..['inclusion_reason'] = v.inclusionReason ?? v.error?.message ?? ''
            ..['max_feature_delta'] = c?.maxDelta
            ..['nan_mismatch'] = c?.nanMismatch;
        }
        rows.add(row);
      }
    }

    // ---------------------------------------------------------------- report
    final out = StringBuffer()
      ..writeln(
        'positive controls: forced lag 0 reproduces the stored row in $controlExact / ${index.length}; ',
      )
      ..writeln('forced lag +7 changes it in $controlChanged / ${index.length}')
      ..writeln()
      ..writeln(
        '| Shift k | n | Resolved | Exact | Off by 1 | Wrong > 1 | Unresolved reasons | Shift-consistent |',
      )
      ..writeln('|---|---|---|---|---|---|---|---|');
    final rec0 = {
      for (final r in rows)
        if (r['shift'] == 0) r['trial']: r['recovered_lag'] as int?,
    };
    String line(String label, Iterable<Map<String, Object?>> rs) {
      final n = rs.length;
      final res = rs.where((r) => r['resolved'] == true).toList();
      final exact = res.where((r) => r['error'] == 0).length;
      final one = res.where((r) => (r['error']! as int).abs() == 1).length;
      final wrong = res.where((r) => (r['error']! as int).abs() > 1).length;
      final reasons = <String, int>{};
      for (final r in rs.where((r) => r['resolved'] != true)) {
        reasons.update(r['reason']! as String, (v) => v + 1, ifAbsent: () => 1);
      }
      final consistent = res.where((r) {
        final z = rec0[r['trial']];
        return z != null && (r['recovered_lag']! as int) - z == r['shift'];
      }).length;
      return '| $label | $n | ${_pct(res.length, n)} | ${_pct(exact, n)} | ${_pct(one, n)} | '
          '${_pct(wrong, n)} ($wrong) | ${reasons.entries.map((e) => '${e.key} ${e.value}').join(', ')} | '
          '${_pct(consistent, n)} |';
    }

    for (final k in shifts) {
      out.writeln(line('$k', rows.where((r) => r['shift'] == k)));
    }
    out.writeln(line('**all**', rows));
    final n = rows.length;
    final exactAll = rows.where((r) => r['resolved'] == true && r['error'] == 0).length;
    final wrongAll = rows.where((r) => r['resolved'] == true && (r['error']! as int).abs() > 1).length;
    final pass = exactAll >= 0.90 * n && wrongAll <= 0.01 * n;
    out
      ..writeln()
      ..writeln(
        'criterion: resolved and exact $exactAll / $n (${_pct(exactAll, n)}, need >= 90 %); '
        'resolved and wrong > 1 frame $wrongAll / $n (${_pct(wrongAll, n)}, need <= 1 %) -> ${pass ? 'PASS' : 'FAIL'}',
      )
      ..writeln()
      ..writeln('resolved but wrong by more than 1 frame:');
    for (final r in rows.where((r) => r['resolved'] == true && (r['error']! as int).abs() > 1)) {
      out.writeln(
        '  ${r['trial']} k=${r['shift']} recovered ${r['recovered_lag']} (iqr ${r['iqr']}; ${r['track_lags']})',
      );
    }
    out
      ..writeln()
      ..writeln('feature rows (resolved cases) vs stored v1b-GPU two_view rows:');
    for (final (label, pick) in [
      (
        'exact lag, not edge-affected',
        (Map<String, Object?> r) => r['error'] == 0 && r['edge_affected'] == false,
      ),
      ('exact lag, edge-affected', (Map<String, Object?> r) => r['error'] == 0 && r['edge_affected'] == true),
      ('lag off by >= 1', (Map<String, Object?> r) => r['error'] != 0),
    ]) {
      final rs = rows.where((r) => r['resolved'] == true && pick(r)).toList();
      final deltas = [for (final r in rs) r['max_feature_delta'] as double?].whereType<double>().toList()
        ..sort();
      final inclChanged = rs.where((r) => r['included'] != r['stored_included']).length;
      final nanChanged = rs.where((r) => (r['nan_mismatch'] as int? ?? 0) > 0).length;
      final exactRows = deltas.where((d) => d <= 1e-6).length;
      out.writeln(
        '  $label: ${rs.length} cases; max |Δ| <= 1e-6 in $exactRows; '
        'median max |Δ| ${deltas.isEmpty ? '-' : deltas[deltas.length ~/ 2].toStringAsExponential(2)}, '
        'max ${deltas.isEmpty ? '-' : deltas.last.toStringAsExponential(2)}; '
        'NaN pattern changed in $nanChanged; inclusion changed in $inclChanged',
      );
    }
    // ignore: avoid_print
    print(out);

    final csv = Platform.environment['SYNC_SHIFT_CSV'];
    if (csv != null) {
      final cols = rows.expand((r) => r.keys).toSet().toList();
      String cell(Object? v) {
        final s = v == null ? '' : (v is double ? (v.isNaN ? 'NaN' : '$v') : '$v');
        return s.contains(',') ? '"$s"' : s;
      }

      File(csv).writeAsStringSync(
        '${cols.join(',')}\n${rows.map((r) => cols.map((c) => cell(r[c])).join(',')).join('\n')}\n',
      );
    }

    expect(controlExact, index.length, reason: 'forced lag 0 must reproduce every stored row');
    expect(controlChanged, greaterThan(index.length ~/ 2), reason: 'a wrong lag must change the rows');
  }, skip: skip);
}
