import 'dart:math' as math;
import 'dart:typed_data';

import 'package:acl_screening/pipeline/events/detect.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_io.dart';

/// D-032 on analytic trajectories, mirroring ml/tests/test_events.py: a descent
/// needs a physical drop and never bridges an unfilled gap. Heights in metres
/// (UP), a constant 0.9 m leg.
const fps = 60.0;
const legM = 0.9;

Float64List legFor(Float64List h) => Float64List(h.length)..fillRange(0, h.length, legM);

/// Ankle height: on the box, free fall, stop at `contact`, 20 frames on the
/// ground, a rebound higher than the box (ml/tests/test_events.py drop_jump).
Float64List dropJump({int contact = 40, double boxM = 0.30, double reboundM = 0.50, int n = 160}) {
  const g = 9.81, dt = 1 / fps;
  final tFall = math.sqrt(2 * boxM / g);
  final h = Float64List(n)..fillRange(0, n, boxM);
  final fall = (tFall / dt).ceil();
  for (var i = contact - fall; i < contact; i++) {
    final t = (contact - i) * dt;
    final s = math.max(tFall - t, 0.0);
    h[i] = math.max(0.0, boxM - 0.5 * g * s * s);
  }
  for (var i = contact; i < contact + 20; i++) {
    h[i] = 0.0;
  }
  final tAir = 2 * math.sqrt(2 * reboundM / g);
  final up = contact + 20;
  for (var i = up; i < n; i++) {
    final t = (i - up) * dt;
    h[i] = t < tAir ? math.max(0.0, math.sqrt(2 * g * reboundM) * t - 0.5 * g * t * t) : 0.0;
  }
  return h;
}

void main() {
  final cfg = loadPipelineConfig();

  test('a foot that stays on the box (2 mm jitter) has no IC', () {
    final rng = math.Random(0);
    double gauss() =>
        math.sqrt(-2 * math.log(1 - rng.nextDouble())) * math.cos(2 * math.pi * rng.nextDouble());
    final h = Float64List.fromList([for (var i = 0; i < 160; i++) 0.30 + 0.002 * gauss()]);
    final e = impact(h, fps, cfg, leg: legFor(h));
    expect([e.frame, e.reason], [null, noDescent]);
    expect(impact(h, fps, cfg, rule: 'd010').ok, isTrue, reason: 'D-010 took the jitter for a descent');
  });

  test('a descent across an unfilled gap has no IC (DESCENT_GAP)', () {
    final h = dropJump()..fillRange(30, 46, double.nan);
    final e = impact(h, fps, cfg, leg: legFor(h));
    expect([e.frame, e.reason], [null, descentGap]);
    final (d, _) = descentWindow(h, fps, cfg, rule: 'd010');
    expect(d, isNotNull, reason: 'D-010 bridged the gap');
  });

  test('a gap after the descent window leaves the IC alone', () {
    final h = dropJump()..fillRange(50, 56, double.nan);
    expect(impact(h, fps, cfg, leg: legFor(h)).frame, 40);
  });

  for (final contact in [40, 47]) {
    test('a clean drop keeps its IC (contact $contact)', () {
      final h = dropJump(contact: contact);
      expect(impact(h, fps, cfg, leg: legFor(h)).frame, contact);
      expect(impact(h, fps, cfg, rule: 'd010').frame, contact);
    });
  }

  test('drop 3 % above / below the minimum', () {
    final need = cfg.minDescentDropLegFraction * legM;
    final above = dropJump(boxM: need * 1.03), below = dropJump(boxM: need * 0.97);
    expect(impact(above, fps, cfg, leg: legFor(above)).ok, isTrue);
    expect(impact(below, fps, cfg, leg: legFor(below)).reason, noDescent);
  });

  test('d032 needs the leg length', () {
    expect(() => impact(dropJump(), fps, cfg), throwsArgumentError);
  });
}
