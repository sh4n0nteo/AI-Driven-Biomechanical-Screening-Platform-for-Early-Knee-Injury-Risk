import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/capture/capture_setup.dart';
import 'package:acl_screening/features/capture/clip_source.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// D-023 capture contract on the New screening page: the side camera's side is
/// asked for two-view and blocks until chosen; mismatched frame rates block.

PickedClip _clip(String name, {double fps = 60, int w = 1080, int h = 1920}) => PickedClip(
  name: name,
  mimeType: 'video/mp4',
  sizeBytes: 1000,
  durationSeconds: 3,
  width: w,
  height: h,
  fps: fps,
  codec: 'avc1',
);

class _Seeded extends CaptureSetupNotifier {
  _Seeded(this.initial);

  final CaptureSetup initial;

  @override
  CaptureSetup build() => initial;
}

Future<void> _pumpNew(WidgetTester tester, CaptureSetup setup) async {
  tester.view.physicalSize = const Size(1440, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        pipelineProvider.overrideWithValue(MockScreeningPipeline(speed: 0, delay: (_) async {})),
        captureSetupProvider.overrideWith(() => _Seeded(setup)),
      ],
      child: const ScreeningApp(),
    ),
  );
  await tester.pump();
  await tester.tap(find.text(S.startScreening).first);
  await tester.pumpAndSettle();
}

AppButton _runButton(WidgetTester tester) =>
    tester.widget<AppButton>(find.widgetWithText(AppButton, S.runScreening));

void main() {
  testWidgets('two-view: a missing side choice blocks Run and says so; choosing a side clears it', (
    tester,
  ) async {
    await _pumpNew(tester, CaptureSetup(frontal: _clip('front.mp4'), sagittal: _clip('side.mp4')));
    final missing = S.validationMessage(ValidationCode.missingSideCameraSide);
    expect(find.text(S.sideCameraQuestion), findsOneWidget);
    expect(find.text(missing), findsOneWidget);
    expect(_runButton(tester).onPressed, isNull);

    await tester.tap(find.text(S.participantSide(ParticipantSide.right)));
    await tester.pumpAndSettle();
    expect(find.text(missing), findsNothing);
    expect(_runButton(tester).onPressed, isNotNull);
    // The diagram now labels the chosen side.
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('two-view: clips at different frame rates block Run with "same frame rate"', (tester) async {
    await _pumpNew(
      tester,
      CaptureSetup(
        frontal: _clip('front.mp4', fps: 60),
        sagittal: _clip('side.mp4', fps: 30),
        sideCamera: ParticipantSide.left,
      ),
    );
    expect(find.text(S.validationMessage(ValidationCode.frameRateMismatch)), findsOneWidget);
    expect(S.validationMessage(ValidationCode.frameRateMismatch), contains('same frame rate'));
    expect(_runButton(tester).onPressed, isNull);
  });

  testWidgets('two-view: portrait front and landscape side block Run with "same orientation"', (
    tester,
  ) async {
    await _pumpNew(
      tester,
      CaptureSetup(
        frontal: _clip('front.mp4'),
        sagittal: _clip('side.mp4', w: 1920, h: 1080),
        sideCamera: ParticipantSide.right,
      ),
    );
    expect(find.text(S.validationMessage(ValidationCode.orientationMismatch)), findsOneWidget);
    expect(_runButton(tester).onPressed, isNull);
  });

  testWidgets('single view asks no side and ignores the side clip', (tester) async {
    await _pumpNew(
      tester,
      CaptureSetup(config: CaptureConfig.singleViewFrontal, frontal: _clip('front.mp4')),
    );
    expect(find.text(S.sideCameraQuestion), findsNothing);
    expect(_runButton(tester).onPressed, isNotNull);
  });
}
