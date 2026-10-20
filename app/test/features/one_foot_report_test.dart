import 'dart:io';

import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/report/report_model.dart';
import 'package:acl_screening/features/report/report_pdf.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../pipeline/golden_io.dart';
import '../pipeline/real_pipeline_test.dart' show resultOf, runReal;

/// D-033 in the report: a one-foot landing (golden one_foot_on_box, through the real
/// pipeline) and a drop too small to detect (golden low_step).

/// "Video checklist: 6 errors", "3 errors", "1 error": a total or partial error count.
final _count = RegExp(r'\b\d+\s+errors?\b', caseSensitive: false);

void main() {
  final at = DateTime(2026, 10, 20, 9);
  Map<String, Object?> input(String name) =>
      readJson('$goldenDir/$name.json.gz')['input']! as Map<String, Object?>;

  group('one foot landed (one_foot_on_box: left NO_DESCENT, right IC 30)', () {
    late ScreeningResult r;
    late ReportModel m;
    setUpAll(() async {
      r = resultOf(await runReal(input('one_foot_on_box')));
      m = ReportModel.from(r, generatedAt: at);
    });

    test('checklist only, for its own reason', () {
      expect(r.oneFootLanding, ParticipantSide.right);
      expect(m.state, ScoreState.checklistOnly);
      expect(m.resultBody, S.stateOneFootBody);
      expect(m.drivers, isEmpty);
    });

    test('no total or partial error count anywhere; the flagged items instead', () {
      final flagged = [
        for (final i in r.explanation!.less.items)
          if (i.state == LessItemState.flagged) i.item.number,
      ];
      expect(m.facts, contains((S.reportChecklist, S.lessFlaggedItems(flagged))));
      final text = [
        m.resultLabel,
        m.resultBody,
        for (final (k, v) in m.facts) '$k $v',
        ...m.notes,
        for (final row in m.lessRows) row.words,
      ];
      expect(text.where(_count.hasMatch), isEmpty);
      // The checklist-bias note is about the total, so it goes too.
      expect(m.notes.where((n) => n.startsWith('On test data, the video checklist')), isEmpty);
    });

    test('the notice and its refilming tip are in the report', () {
      expect(m.notes, contains('${S.oneFootTitle(ParticipantSide.right)}. ${S.oneFootBody}'));
      expect(
        m.notes.any((n) => n.contains("Make sure both feet stay in frame and aren't hidden behind the box")),
        isTrue,
      );
    });

    test('each row says what it was measured on, or why it was not assessed', () {
      for (final row in m.lessRows) {
        final item = LessItem.values[row.number - 1];
        final res = r.explanation!.less.of(item);
        if (item.footScope == FootScope.bothFeet) {
          expect(row.words, S.lessNeedsBothFeet);
        } else if (res.leg != null) {
          expect(row.words, endsWith('(right leg only)'));
        }
      }
      expect(
        m.lessRows.where((w) => w.words == S.lessNeedsBothFeet),
        hasLength(8),
      ); // 2, 7, 8, 11, 12, 13, 16, 17
    });

    test('the PDF builds, two pages', () async {
      final fonts = ReportFonts(
        regular: _font('assets/fonts/inter/Inter-Regular.ttf'),
        medium: _font('assets/fonts/inter/Inter-Medium.ttf'),
        semibold: _font('assets/fonts/inter/Inter-SemiBold.ttf'),
        mono: _font('assets/fonts/jetbrains_mono/JetBrainsMono-Regular.ttf'),
      );
      final pdf = await buildReportPdf(m, fonts);
      expect(RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)).length, 2);
    });
  });

  test(
    'a drop too small to detect (low_step: NO_DESCENT both feet): the reason names it, with the fix',
    () async {
      // Single view: the 30-frame golden is too short for the two-view sync, which runs first.
      final r = resultOf(await runReal(input('low_step'), twoView: false));
      expect(r.state, ScoreState.unableToAssess);
      expect(r.quality.reasons.last, QualityReasonCode.dropTooSmall);
      expect((r.quality.code, r.quality.detail), ('NO_EVENTS', 'NO_DESCENT'));
      final m = ReportModel.from(r, generatedAt: at);
      expect(m.failure!.title, 'The drop was too small to detect a landing');
      expect(m.failure!.tips.first, 'Use a box about 30 cm high (the LESS protocol height).');
    },
  );

  test(
    'both feet lose their descent to a gap (far_leg_no_ic, DESCENT_GAP): no landing, not "drop too small"',
    () async {
      final r = resultOf(await runReal(input('far_leg_no_ic'), twoView: false));
      expect(r.quality.code, 'NO_EVENTS');
      expect(r.quality.reasons.last, QualityReasonCode.landingNotDetected);
    },
  );
}

pw.Font _font(String p) => pw.Font.ttf(File(p).readAsBytesSync().buffer.asByteData());
