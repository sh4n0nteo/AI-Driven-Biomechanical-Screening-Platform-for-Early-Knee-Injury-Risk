import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/synthetic_dvj.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('generator', () {
    test('produces 2.5 s at 60 fps with 33 landmarks per frame, both views', () {
      final pose = generateDvj(const DvjParams(seed: 1)).pose;
      expect(pose.fps, 60);
      expect(pose.frameCount, 150);
      expect(pose.sagittal, isNotNull);
      expect(pose.frontal.frames.every((f) => f.landmarks.length == landmarkCount), isTrue);
    });

    test('is deterministic for a seed and varies across seeds', () {
      List<double> xs(int seed) => [
        for (final f in generateDvj(DvjParams(seed: seed)).pose.frontal.frames) f[PoseLandmark.leftKnee].x,
      ];
      expect(xs(7), xs(7));
      expect(xs(7), isNot(xs(8)));
    });

    test('single-view capture has no side-camera sequence', () {
      expect(generateDvj(const DvjParams(seed: 1, twoView: false)).pose.sagittal, isNull);
    });
  });

  group('kinematics agree with the commanded movement', () {
    final params = const DvjParams(seed: 11);
    final trial = generateDvj(params);
    final k = KinematicSeries.fromPose(trial.pose);
    final events = detectLandingEvents(trial.pose, k)!;

    test('event detection finds the true contact frame for each leg', () {
      expect(events.left.icFrame, trial.truth.icFrameLeft);
      expect(events.right.icFrame, trial.truth.icFrameRight);
      expect(events.left.kfmaxFrame, greaterThan(events.left.icFrame));
    });

    test('peak knee flexion is within 4 degrees of the commanded peak', () {
      final peak = k.kneeFlexionLeft[events.left.kfmaxFrame];
      expect(peak, closeTo(params.peakKneeFlexionDeg, 4));
    });

    test('stance width and toe angle at contact match the commanded values', () {
      final ic = events.icFrame;
      expect(stanceWidthRatio(trial.pose.frontal, ic), closeTo(params.stanceWidthRatio, 0.03));
      expect(footAngle(trial.pose.sagittal!, ic, Side.left), closeTo(params.toeAngleIcDeg, 3));
    });

    // Stated limitation: the frontal estimate is approximate. Its worst case is
    // at contact, where a toe-down foot tilts the shank (about 6.5 degrees).
    test('frontal foreshortening estimate stays within 7 degrees of the side view through the landing', () {
      final estimator = FrontalKneeFlexionEstimator(trial.pose.frontal);
      for (var f = events.icFrame; f <= events.left.kfmaxFrame; f++) {
        expect(estimator.estimate(f, Side.left), closeTo(k.kneeFlexionLeft[f], 7), reason: 'frame $f');
      }
    });
  });

  test('no drop from the box means no landing is detected', () {
    final trial = generateDvj(DemoTrial.e.params);
    expect(detectLandingEvents(trial.pose, KinematicSeries.fromPose(trial.pose)), isNull);
  });
}
