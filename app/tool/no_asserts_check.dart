// The trial-events guard with asserts OFF, as in the profile and release builds
// (flutter test always runs with asserts on). Pure Dart: the domain layer has no
// Flutter imports (source_policy_test), so it runs outside flutter test:
//
//   cd app && dart run tool/no_asserts_check.dart                      # Dart VM, asserts off by default
//   cd app && dart compile js -O2 -o /tmp/nac.js tool/no_asserts_check.dart && node /tmp/nac.js
//                                                                      # dart2js -O2, as the release web build
//
// Exits non-zero on failure. frameForFeature (features/shared, Flutter) is covered by
// test/domain/trial_events_guard_test.dart; its guard is a plain check, not an assert.
import 'dart:io' show exitCode;

import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/synthetic_dvj.dart';
import 'package:acl_screening/domain/domain.dart';

void main() {
  var assertsOn = false;
  assert(assertsOn = true);
  final failures = <String>[];
  if (assertsOn) failures.add('asserts are ON: this check must run with asserts off');

  final pose = generateDvj(DemoTrial.a.params).pose;
  final k = KinematicSeries.fromPose(pose);
  const trial = LandingEvents.trial(icFrame: 37, kfmaxFrame: 52, fps: 60);
  try {
    if (extractFeatures(pose, k, trial) != null) failures.add('extractFeatures(trial events) is not null');
  } catch (e) {
    failures.add('extractFeatures(trial events) threw $e');
  }
  // Positive control: per-leg events still give features.
  final sided = detectLandingEvents(pose, k);
  if (sided == null || (extractFeatures(pose, k, sided)?.values.isEmpty ?? true)) {
    failures.add('extractFeatures(per-leg events) gave no features');
  }

  // ignore: avoid_print
  print(
    failures.isEmpty
        ? 'no_asserts_check: OK (asserts off)'
        : 'no_asserts_check: FAILED\n${failures.join('\n')}',
  );
  if (failures.isNotEmpty) exitCode = 1;
}
