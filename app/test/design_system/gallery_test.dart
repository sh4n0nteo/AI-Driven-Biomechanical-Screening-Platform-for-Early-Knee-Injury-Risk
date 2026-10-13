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

  // Regression: between the compact and expanded breakpoints the gallery
  // shows one theme, so cards lay out at full width (different code paths).
  for (final width in [800.0, 1024, 1100, 1279]) {
    testWidgets('gallery renders single column at ${width.toInt()} px without layout errors', (tester) async {
      await _pump(tester, Size(width.toDouble(), 900));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('gallery renders single column at phone width without layout errors', (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching to a single theme at desktop width lays out cleanly', (tester) async {
    await _pump(tester, const Size(1440, 900));
    await tester.tap(find.text(S.themeLight));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(S.themeDark));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(1440, 900), Size(1024, 900), Size(390, 844)]) {
    testWidgets('indexed headings and backdrop render cleanly at ${size.width.toInt()} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const GalleryPage()));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('01'), findsWidgets);
      // Performance guard: the dot-grid backdrop must sit behind the scroll
      // view, never inside it, or every scroll frame repaints the grid.
      for (final element in find.byType(PageBackdrop).evaluate()) {
        expect(element.findAncestorWidgetOfExactType<SingleChildScrollView>(), isNull);
        expect(element.findAncestorWidgetOfExactType<Scrollable>(), isNull);
      }
    });
  }

  testWidgets('AppCard with a header is safe inside IntrinsicHeight', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: AppCard(
                    title: S.galleryCardTitle,
                    trailing: OnDeviceBadge(),
                    child: Text(S.galleryCardBody),
                  ),
                ),
                Expanded(
                  child: AppCard(title: S.galleryInteractive, child: Text(S.galleryCardBody)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
