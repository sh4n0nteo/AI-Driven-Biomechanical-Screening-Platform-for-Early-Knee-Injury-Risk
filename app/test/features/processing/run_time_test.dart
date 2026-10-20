import 'package:acl_screening/features/processing/run_time.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('expectedRunTime: frames x the ms/frame measured in this run (D-032)', () {
    test('a quarter of the frames in 5 s of pose: 20 s of pose, plus the 1 s before it', () {
      // 360 frames, 90 done in 5 s: 55.6 ms/frame x 360 = 20 s.
      expect(
        expectedRunTime(
          beforePose: const Duration(seconds: 1),
          poseElapsed: const Duration(seconds: 5),
          poseFraction: 90 / 360,
        ),
        const Duration(seconds: 21),
      );
    });

    test('nothing until 5 % of the frames and one second of pose are measured', () {
      Duration? e(double f, int ms) => expectedRunTime(
        beforePose: Duration.zero,
        poseElapsed: Duration(milliseconds: ms),
        poseFraction: f,
      );
      expect(e(0.04, 3000), isNull);
      expect(e(0.5, 999), isNull);
      expect(e(0.05, 1000), const Duration(seconds: 20));
    });

    test('exact once pose has finished', () {
      expect(
        expectedRunTime(
          beforePose: const Duration(milliseconds: 400),
          poseElapsed: const Duration(seconds: 99),
          poseFraction: 1,
          poseMs: 26000,
        ),
        const Duration(milliseconds: 26400),
      );
    });
  });

  test('rounded up: whole seconds below 10 s, then to the next 5 s', () {
    expect(roundedSeconds(const Duration(milliseconds: 3200)), 4);
    expect(roundedSeconds(const Duration(seconds: 10)), 10);
    expect(roundedSeconds(const Duration(milliseconds: 21400)), 25);
    expect(roundedSeconds(const Duration(seconds: 25)), 25);
  });

  test('the line names the clips and the device', () {
    expect(S.expectedTime(25, 2), 'About 25 s for two clips on this device');
    expect(S.expectedTime(15, 1), 'About 15 s for one clip on this device');
    expect(S.elapsedTime(12), 'Elapsed 12 s');
  });
}
