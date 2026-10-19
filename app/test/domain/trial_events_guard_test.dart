import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/data/mock/synthetic_dvj.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/results/drivers_card.dart';
import 'package:acl_screening/features/shared/playback_controller.dart';
import 'package:acl_screening/features/shared/presentation.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Trial-level landing events (D-027: the real pipeline's, no per-leg events)
/// must never reach code that needs per-leg events and throw. The guards are
/// plain checks, not asserts, so they hold in profile and release builds;
/// tool/no_asserts_check.dart runs the domain guard with asserts off.
void main() {
  const trialEvents = LandingEvents.trial(icFrame: 37, kfmaxFrame: 52, fps: 60);
  const perLeg = [
    FeatureId.kneeFlexionIcLeft,
    FeatureId.kneeFlexionIcRight,
    FeatureId.fppaIcLeft,
    FeatureId.fppaIcRight,
    FeatureId.footAngleIcLeft,
    FeatureId.footAngleIcRight,
    FeatureId.kneeFlexionPeakLeft,
    FeatureId.kneeFlexionPeakRight,
    FeatureId.fppaPeakLeft,
    FeatureId.fppaPeakRight,
  ];

  test('extractFeatures: null for trial events, a vector for per-leg events', () {
    final pose = generateDvj(DemoTrial.a.params).pose;
    final k = KinematicSeries.fromPose(pose);
    expect(extractFeatures(pose, k, trialEvents), isNull);
    // Positive control: the same trial with per-leg events still extracts.
    final sided = detectLandingEvents(pose, k)!;
    expect(extractFeatures(pose, k, sided)!.values, isNotEmpty);
  });

  test('frameForFeature: no frame for a per-leg feature on trial events; trial frames otherwise', () {
    for (final id in perLeg) {
      expect(frameForFeature(id, trialEvents), isNull, reason: id.name);
    }
    expect(frameForFeature(FeatureId.kneeFlexionDisplacement, trialEvents), 52);
    expect(frameForFeature(FeatureId.stanceWidthIc, trialEvents), 37);
    // Positive control: per-leg events give each leg's own frames.
    const sided = LandingEvents(
      left: SideEvents(icFrame: 24, kfmaxFrame: 40),
      right: SideEvents(icFrame: 27, kfmaxFrame: 42),
      fps: 60,
    );
    expect(frameForFeature(FeatureId.kneeFlexionIcRight, sided), 27);
    expect(frameForFeature(FeatureId.fppaPeakLeft, sided), 40);
  });

  testWidgets('drivers card on trial events: per-leg rows offer no jump, nothing throws', (tester) async {
    final events = await tester.runAsync(
      () => MockScreeningPipeline(
        speed: 0,
        delay: (_) async {},
      ).run(VideoInput.demo(DemoTrial.a.id), DemoTrial.a.config).toList(),
    );
    final explanation = events!.whereType<PipelineCompleted>().single.result.explanation!;
    final controller = PlaybackController(length: 100, fps: 60);
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DriversCard(explanation: explanation, events: trialEvents, controller: controller),
          ),
        ),
      ),
    );
    await tester.tap(find.text(S.showAll));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final rows = tester.widgetList<AttributionRow>(find.byType(AttributionRow)).toList();
    final ranked = explanation.ranked;
    expect(rows, hasLength(ranked.length));
    var perLegSeen = 0;
    for (var i = 0; i < rows.length; i++) {
      final legOnly = ranked[i].feature != null && perLeg.contains(ranked[i].feature);
      if (legOnly) perLegSeen++;
      expect(rows[i].onTap == null, legOnly, reason: '${ranked[i].feature}');
    }
    // The demo explanation must actually contain per-leg features, or this test proves nothing.
    expect(perLegSeen, greaterThan(0));
  });
}
