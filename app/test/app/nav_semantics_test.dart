import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Each nav-rail item is one button announced once by its label, not the
/// label twice (the button's label plus its own text).
void main() {
  testWidgets('nav-rail buttons announce their label once', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [pipelineProvider.overrideWithValue(MockScreeningPipeline(speed: 0, delay: (_) async {}))],
        child: const ScreeningApp(),
      ),
    );
    await tester.pump();
    for (final label in [S.navHome, S.navSession, S.navMethodology]) {
      expect(
        find.semantics.byPredicate((n) => n.label == label && n.flagsCollection.isButton),
        findsOne,
        reason: label,
      );
    }
    handle.dispose();
  });
}
