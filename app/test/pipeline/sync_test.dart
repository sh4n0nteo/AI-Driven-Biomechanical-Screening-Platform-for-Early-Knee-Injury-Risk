import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:acl_screening/pipeline/config.dart';
import 'package:acl_screening/pipeline/kinematics/sources.dart';
import 'package:acl_screening/pipeline/pose/browser.dart';
import 'package:acl_screening/pipeline/pose/preprocess.dart';
import 'package:acl_screening/pipeline/pose/sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// D-023 c, analytic ground truth: synthetic drop-jump vertical tracks cut
/// from one long timeline, so the lag between the two views is known exactly.
/// Constants come from shared/capture_sync.json (60 fps: max lag 600 frames,
/// minimum overlap 60 frames).

const fps = 60.0;
final int seed = () {
  final json = jsonDecode(File('../shared/pipeline_config.json').readAsStringSync()) as Map<String, Object?>;
  final constants = json['constants']! as Map<String, Object?>;
  return (constants['GLOBAL_SEED']! as Map<String, Object?>)['value']! as int;
}();

double _smooth(double x) => x <= 0 ? 0 : (x >= 1 ? 1 : x * x * (3 - 2 * x));
double _bump(double x, double s) => math.exp(-x * x / (2 * s * s));

/// Vertical displacement (image y, DOWN) of a drop jump starting at global
/// frame [e]: drop off the box, landing dip, rebound up, second landing, stand.
double _jump(int t, int e) {
  final x = (t - e).toDouble();
  return 0.15 * _smooth(x / 20) + 0.06 * _bump(x - 30, 6) - 0.25 * _bump(x - 60, 8) + 0.05 * _bump(x - 82, 5);
}

class _Clip {
  _Clip(this.n)
    : rows = List.generate(n, (_) => Float64List(coordinateCount)..fillRange(0, coordinateCount, double.nan));

  final int n;
  final List<Float64List> rows;

  Preprocessed get pre => Preprocessed(
    frame: List.generate(n, (i) => i),
    gatePass: List.filled(n, true),
    filled: List.filled(n, false),
    coords: rows,
    gaps: const [],
  );
}

/// Frontal = global frames [0, nf); lateral = global frames [lag, lag + nl),
/// so lateral frame j shows frontal frame j + lag. Each landmark gets its own
/// offset and gain per view (different camera height and distance).
(Preprocessed, Preprocessed) _pair({
  required int lag,
  int nf = 720,
  int nl = 720,
  int? event,
  double noise = 0.002,
  Map<int, int>? lagOf, // landmark -> its own lag (to make tracks disagree)
  Set<int> flat = const {},
  int nanFrom = -1,
  int nanLen = 0,
}) {
  final rnd = math.Random(seed);
  double gauss() => math.sqrt(-2 * math.log(1 - rnd.nextDouble())) * math.cos(2 * math.pi * rnd.nextDouble());
  // The event sits in the middle of the overlap, wherever the lag puts it.
  final e = event ?? ((math.max(0, lag) + math.min(nf, lag + nl)) ~/ 2 - 45);
  final f = _Clip(nf);
  final l = _Clip(nl);
  final lms = [11, 12, 23, 24, 25, 26, 27, 28, 31, 32];
  for (final (k, i) in lms.indexed) {
    for (var t = 0; t < nf; t++) {
      f.rows[t][lmCol(i, 1)] = 0.3 + 0.02 * k + (1.1 - 0.05 * k) * _jump(t, e) + noise * gauss();
    }
    final li = lagOf?[i] ?? lag;
    for (var j = 0; j < nl; j++) {
      final y = flat.contains(i)
          ? 0.5
          : 0.2 + 0.03 * k + (0.8 + 0.04 * k) * _jump(j + li, e) + noise * gauss();
      l.rows[j][lmCol(i, 1)] = (j >= nanFrom && j < nanFrom + nanLen) ? double.nan : y;
    }
  }
  return (f.pre, l.pre);
}

SyncResult _sync((Preprocessed, Preprocessed) p, {String side = 'right', double fpsL = fps}) =>
    estimateLag(p.$1, p.$2, side, fps, fpsL, SyncConfig.current);

void main() {
  final cfg = SyncConfig.current;
  final maxLag = (cfg.maxLagS * fps).round();

  test('the constants the tests assume', () {
    expect(maxLag, 600);
    expect((cfg.minOverlapS * fps).round(), 60);
    expect(cfg.minTracks, 3);
  });

  group('known lags are recovered exactly', () {
    for (final lag in [0, 1, -1, 7, -7, 60, -60, 599, -599]) {
      test('lag $lag', () {
        final r = _sync(_pair(lag: lag));
        expect(r.resolved, isTrue, reason: '${r.reason} ${r.perTrackLags}');
        expect(r.lag, lag);
        expect(r.perTrackLags.values, everyElement(lag));
        expect(r.iqr, 0);
      });
    }
  });

  test('at the search edge (|lag| = max) no track votes: unresolved, never a guess', () {
    for (final lag in [maxLag, -maxLag]) {
      final r = _sync(_pair(lag: lag));
      expect(r.resolved, isFalse);
      expect(r.reason, syncTooFewTracks);
      expect(r.lag, isNull);
    }
  });

  test('beyond the max lag: unresolved', () {
    for (final lag in [650, -650]) {
      final r = _sync(_pair(lag: lag, nf: 800, nl: 800));
      expect(r.resolved, isFalse, reason: '${r.perTrackLags}');
      expect(r.lag, isNull);
    }
  });

  test('either near side uses that side\'s landmarks', () {
    expect(syncTracks('left')['knee'], [25]);
    expect(syncTracks('right')['knee'], [26]);
    expect(syncTracks('left')['shoulder_mid'], [11, 12]);
    expect(_sync(_pair(lag: 13), side: 'left').lag, 13);
  });

  test('noise: still exact at 4x the default noise', () {
    final r = _sync(_pair(lag: -23, noise: 0.008));
    expect(r.lag, -23, reason: '${r.perTrackLags}');
  });

  test('missing frames (a NaN run in the lateral clip) do not move the lag', () {
    final r = _sync(_pair(lag: 31, nl: 400, nanFrom: 100, nanLen: 25));
    expect(r.lag, 31, reason: '${r.perTrackLags}');
  });

  test('a flat track does not vote; the others still resolve', () {
    final r = _sync(_pair(lag: 5, flat: {26})); // the near knee, right side
    expect(r.perTrackLags['knee'], isNull);
    expect(r.resolved, isTrue);
    expect(r.lag, 5);
  });

  test('too few voting tracks: SYNC_TOO_FEW_TRACKS', () {
    final r = _sync(_pair(lag: 5, flat: {26, 28, 32})); // knee, ankle, foot index
    expect(r.perTrackLags.values.whereType<int>(), hasLength(2));
    expect(r.reason, syncTooFewTracks);
    expect(r.lag, isNull);
  });

  test('tracks that disagree: SYNC_LAGS_DISAGREE (IQR > 1 frame)', () {
    final r = _sync(_pair(lag: 0, lagOf: {26: 20, 24: 20, 28: 40}, nl: 600, nf: 600, event: 250));
    expect(r.perTrackLags.values.toSet(), containsAll([0, 20, 40]));
    expect(r.iqr, greaterThan(1));
    expect(r.reason, syncLagsDisagree);
    expect(r.lag, isNull);
  });

  test('a one-frame spread (IQR <= 1) resolves to the low median', () {
    // Votes 3, 3, 4, 4, 4: IQR 1, low median sorted[2] = 4.
    final r = _sync(_pair(lag: 4, lagOf: {28: 3, 32: 3}, nl: 600, nf: 600, event: 250));
    expect(r.iqr, 1);
    expect(r.lag, 4);
  });

  test('overlap below the minimum: no lag is scored', () {
    expect(laggedPearson(Float64List(59)..[0] = 1, Float64List(59)..[1] = 1, 0, 60), isNaN);
    final r = _sync(_pair(lag: 0, nf: 50, nl: 50, event: 0));
    expect(r.perTrackLags.values, everyElement(isNull));
    expect(r.reason, syncTooFewTracks);
  });

  test('frame rates beyond the tolerance: SYNC_FPS_MISMATCH', () {
    expect(_sync(_pair(lag: 0), fpsL: 30).reason, syncFpsMismatch);
    expect(_sync(_pair(lag: 0), fpsL: 59.94).resolved, isTrue); // 0.1 %
  });

  group('alignLateral', () {
    Preprocessed lat(int n, List<Gap> gaps) => Preprocessed(
      frame: List.generate(n, (i) => i),
      gatePass: List.generate(n, (i) => i.isEven),
      filled: List.filled(n, false),
      coords: [
        for (var i = 0; i < n; i++) Float64List(coordinateCount)..fillRange(0, coordinateCount, i.toDouble()),
      ],
      gaps: gaps,
    );
    final frontalFrames = List.generate(10, (i) => i);

    test('lag > 0: row i = lateral row i - lag; uncovered head is a SYNC_NO_OVERLAP gap', () {
      final a = alignLateral(lat(10, [const Gap('GAP_GT_3', 2, 6)]), 3, frontalFrames);
      expect(a.frame, frontalFrames);
      expect(a.coords[3][0], 0);
      expect(a.coords[9][0], 6);
      expect(a.coords[2][0], isNaN);
      expect(a.gatePass.take(3), everyElement(isFalse));
      expect(a.gatePass[3], isTrue); // lateral row 0
      expect([for (final g in a.gaps) (g.code, g.start, g.end)], [(syncNoOverlap, 0, 2), ('GAP_GT_3', 5, 9)]);
    });

    test('lag < 0: the lateral started earlier; a shorter lateral leaves a SYNC_NO_OVERLAP tail', () {
      final a = alignLateral(lat(8, [const Gap('GAP_GT_3', 0, 3)]), -2, frontalFrames);
      expect(a.coords[0][0], 2);
      expect(a.coords[5][0], 7);
      expect(a.coords[6][0], isNaN);
      expect([for (final g in a.gaps) (g.code, g.start, g.end)], [('GAP_GT_3', 0, 1), (syncNoOverlap, 6, 9)]);
    });

    test('no overlap at all: one SYNC_NO_OVERLAP gap over the whole axis', () {
      final a = alignLateral(lat(5, const []), 20, frontalFrames);
      expect([for (final g in a.gaps) (g.code, g.start, g.end)], [(syncNoOverlap, 0, 9)]);
      expect(a.coords.every((r) => r[0].isNaN), isTrue);
    });

    test('lag 0 on equal lengths is the identity', () {
      final l = lat(10, [const Gap('RUN_LE_PADLEN', 4, 5)]);
      final a = alignLateral(l, 0, frontalFrames);
      expect(a.gatePass, l.gatePass);
      expect([for (var i = 0; i < 10; i++) a.coords[i][0]], [for (var i = 0; i < 10; i++) i.toDouble()]);
      expect(a.gaps.single.code, 'RUN_LE_PADLEN');
    });

    test('the aligned lateral is on the frontal axis, as twoView requires', () {
      final (f, l) = _pair(lag: 12, nf: 200, nl: 150);
      final r = _sync((f, l));
      final a = alignLateral(l, r.lag!, f.frame);
      expect(() => twoView(f, a, 'right', 720, 1280, fps), returnsNormally);
    });
  });
}
