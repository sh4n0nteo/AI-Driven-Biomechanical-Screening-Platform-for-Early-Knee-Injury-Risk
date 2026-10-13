import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

/// A one-frame sequence with chosen pixel positions (1000 x 1000 image).
LandmarkSequence _frame(Map<PoseLandmark, (double, double)> px) {
  final lms = [
    for (final l in PoseLandmark.values) Landmark((px[l]?.$1 ?? 500) / 1000, (px[l]?.$2 ?? 500) / 1000, 0, 1),
  ];
  return LandmarkSequence(
    view: CameraView.frontal,
    fps: 60,
    imageWidth: 1000,
    imageHeight: 1000,
    frames: [PoseFrame(lms)],
  );
}

void main() {
  test('straight leg has zero knee flexion; a right-angle bend has 90', () {
    final straight = _frame({
      PoseLandmark.leftHip: (500, 300),
      PoseLandmark.leftKnee: (500, 500),
      PoseLandmark.leftAnkle: (500, 700),
    });
    expect(kneeFlexion(straight, 0, Side.left), closeTo(0, 1e-9));
    final bent = _frame({
      PoseLandmark.leftHip: (300, 500),
      PoseLandmark.leftKnee: (500, 500),
      PoseLandmark.leftAnkle: (500, 700),
    });
    expect(kneeFlexion(bent, 0, Side.left), closeTo(90, 1e-9));
  });

  test('FPPA is positive when the knee is medial to the hip-ankle line, negative when lateral', () {
    // Left leg on image right (x > midline at 500).
    Map<PoseLandmark, (double, double)> leg(double kneeX) => {
      PoseLandmark.leftHip: (600, 300),
      PoseLandmark.rightHip: (400, 300),
      PoseLandmark.leftKnee: (kneeX, 500),
      PoseLandmark.leftAnkle: (600, 700),
    };
    expect(fppa(_frame(leg(560)), 0, Side.left), greaterThan(0));
    expect(fppa(_frame(leg(640)), 0, Side.left), lessThan(0));
    expect(fppa(_frame(leg(600)), 0, Side.left), closeTo(0, 1e-9));
  });

  test('angles use pixel space, so non-square images do not distort them', () {
    // 2000 x 1000 image. In pixels the thigh runs +100 x, +100 y (45 degrees
    // off the vertical shank); in normalised units it would read 26.6 degrees.
    final lms = [
      for (final l in PoseLandmark.values)
        switch (l) {
          PoseLandmark.leftHip => const Landmark(0.50, 0.25, 0, 1),
          PoseLandmark.leftKnee => const Landmark(0.55, 0.35, 0, 1),
          PoseLandmark.leftAnkle => const Landmark(0.55, 0.55, 0, 1),
          _ => const Landmark(0.5, 0.5, 0, 1),
        },
    ];
    final s = LandmarkSequence(
      view: CameraView.sagittal,
      fps: 60,
      imageWidth: 2000,
      imageHeight: 1000,
      frames: [PoseFrame(lms)],
    );
    expect(kneeFlexion(s, 0, Side.left), closeTo(45, 1e-9));
  });

  test('stance width ratio is ankle separation over shoulder width', () {
    final s = _frame({
      PoseLandmark.leftShoulder: (600, 200),
      PoseLandmark.rightShoulder: (400, 200),
      PoseLandmark.leftAnkle: (580, 800),
      PoseLandmark.rightAnkle: (420, 800),
    });
    expect(stanceWidthRatio(s, 0), closeTo(0.8, 1e-9));
  });
}
