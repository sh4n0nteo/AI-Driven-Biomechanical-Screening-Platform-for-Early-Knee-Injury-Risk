import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/build_info.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// D-030 6: the home footer names the build that is running.
void main() {
  test('the build label for each state of build.json', () {
    expect(buildLabelFor(const AsyncData('474af1a73b215994')), '474af1a73b215994');
    expect(buildLabelFor(const AsyncData(null)), S.buildDevelopment);
    expect(buildLabelFor(AsyncError(StateError('x'), StackTrace.empty)), S.buildDevelopment);
    expect(buildLabelFor(const AsyncLoading()), S.buildChecking);
  });

  Future<void> pumpHome(WidgetTester tester, {String? served}) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        pipelineProvider.overrideWithValue(MockScreeningPipeline(speed: 0, delay: (_) async {})),
        if (served != null) buildIdProvider.overrideWith((ref) async => served),
      ],
      child: const ScreeningApp(),
    ));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('the footer shows the served build', (tester) async {
    await pumpHome(tester, served: '474af1a73b215994');
    expect(find.textContaining('474af1a73b215994', findRichText: true), findsOneWidget);
  });

  testWidgets('the footer says "development build" where no build.json is served', (tester) async {
    await pumpHome(tester); // the test VM has none
    expect(find.textContaining(S.buildDevelopment, findRichText: true), findsOneWidget);
  });
}
