import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/results/score_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/expected_score.dart';

/// The result reveal (D-031 5): the estimate counts at the precision the line
/// shows, and the state never appears before the count and range have landed.
void main() {
  Future<ScreeningResult> demoA(WidgetTester tester) async {
    final events = await tester.runAsync(
      () => MockScreeningPipeline(
        speed: 0,
        delay: (_) async {},
      ).run(VideoInput.demo(DemoTrial.a.id), DemoTrial.a.config).toList(),
    );
    return (events!.last as PipelineCompleted).result;
  }

  Future<void> pumpCard(WidgetTester tester, ScreeningResult r, {bool reveal = true, bool reduce = false}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Reveal(
                    enabled: reveal,
                    child: ScoreCard(result: r),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  String scoreLine(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? t.textSpan!.toPlainText())
      .singleWhere((s) => s.contains('(range'));

  double badgeOpacity(WidgetTester tester) => tester
      .widgetList<FadeTransition>(
        find.ancestor(of: find.byType(VerdictBadge), matching: find.byType(FadeTransition)),
      )
      .fold(1.0, (a, f) => a * f.opacity.value);

  testWidgets('count lands at one decimal before the state appears', (tester) async {
    final r = await demoA(tester);
    final want = ExpectedScore.of(r);
    await pumpCard(tester, r);

    final seen = <String>{};
    for (var ms = 0; ms <= Reveal.resultsTotal.inMilliseconds + 100; ms += 16) {
      final line = scoreLine(tester);
      seen.add(line);
      // One decimal throughout: no "3.17" on the way to "3.2".
      expect(line, matches(RegExp(r'^\d+\.\d \(range')), reason: 'at $ms ms');
      if (badgeOpacity(tester) > 0) {
        expect(line, want.line, reason: 'state visible at $ms ms before the count landed');
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Positive control: the reveal really ran (intermediate values were shown).
    expect(seen.length, greaterThan(3));
    expect(scoreLine(tester), want.line);
    expect(badgeOpacity(tester), 1);
  });

  testWidgets('reduced motion: final line and state on the first frame', (tester) async {
    final r = await demoA(tester);
    await pumpCard(tester, r, reduce: true);
    expect(scoreLine(tester), ExpectedScore.of(r).line);
    expect(badgeOpacity(tester), 1);
  });

  testWidgets('no reveal (opened from the session list): at rest on the first frame', (tester) async {
    final r = await demoA(tester);
    await pumpCard(tester, r, reveal: false);
    expect(scoreLine(tester), ExpectedScore.of(r).line);
    expect(badgeOpacity(tester), 1);
  });
}
