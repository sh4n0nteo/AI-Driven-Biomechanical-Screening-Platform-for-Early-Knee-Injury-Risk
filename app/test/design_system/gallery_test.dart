import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/features/design_system_gallery/gallery_page.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.light(), darkTheme: AppTheme.dark(), home: const GalleryPage()),
  );
  await tester.pump();
}

void main() {
  testWidgets('gallery renders side by side at desktop width without layout errors', (tester) async {
    await _pump(tester, const Size(1440, 900));
    expect(tester.takeException(), isNull);
    expect(find.text(S.galleryTitle), findsOneWidget);
    // Light and dark columns each render every verdict tone.
    expect(find.byType(VerdictBadge), findsNWidgets(2 * 3 * 3));
  });

  testWidgets('gallery renders single column at phone width without layout errors', (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
  });

  testWidgets('every verdict badge carries an icon and a text label (not colour alone)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              VerdictBadge(tone: RiskTone.elevated),
              VerdictBadge(tone: RiskTone.typical),
              VerdictBadge(tone: RiskTone.insufficient),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(AppIcons.elevated), findsOneWidget);
    expect(find.byIcon(AppIcons.typical), findsOneWidget);
    expect(find.byIcon(AppIcons.insufficient), findsOneWidget);
    expect(find.text(S.verdictElevated), findsOneWidget);
    expect(find.text(S.verdictTypical), findsOneWidget);
    expect(find.text(S.verdictInsufficient), findsOneWidget);
  });
}
