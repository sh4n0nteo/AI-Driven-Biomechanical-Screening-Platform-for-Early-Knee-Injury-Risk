import 'dart:io';

import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/report/report_model.dart';
import 'package:acl_screening/features/report/report_pdf.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../support/expected_score.dart';
import '../pipeline/golden_io.dart';
import '../pipeline/real_pipeline_test.dart' show runReal, resultOf;

Future<ScreeningResult> _result(DemoTrial t) async {
  final last = (await MockScreeningPipeline(
    speed: 0,
    delay: (_) async {},
  ).run(VideoInput.demo(t.id), t.config).toList()).last;
  return switch (last) {
    PipelineCompleted(:final result) => result,
    PipelineFailed(:final result?) => result,
    _ => throw StateError('no result'),
  };
}

ReportFonts _fonts() {
  pw.Font font(String p) => pw.Font.ttf(File(p).readAsBytesSync().buffer.asByteData());
  return ReportFonts(
    regular: font('assets/fonts/inter/Inter-Regular.ttf'),
    medium: font('assets/fonts/inter/Inter-Medium.ttf'),
    semibold: font('assets/fonts/inter/Inter-SemiBold.ttf'),
    mono: font('assets/fonts/jetbrains_mono/JetBrainsMono-Regular.ttf'),
  );
}

/// Pages in a PDF: count the page objects.
int _pages(List<int> pdf) => RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)).length;

void main() {
  final at = DateTime(2026, 10, 13, 14, 5);

  test('scored trial: two A4 pages (result, then the 17-item checklist)', () async {
    final r = await _result(DemoTrial.a);
    final m = ReportModel.from(r, generatedAt: at);
    expect(m.lessRows, hasLength(lessItemCount));
    expect(m.drivers, hasLength(5));
    expect(m.isDemo, isTrue);
    final want = ExpectedScore.of(r);
    expect(m.state, want.state);
    expect(m.resultLabel, want.stateText);
    expect(m.facts, contains((S.reportEstimate, want.line)));
    expect(m.facts, contains((S.reportChecklist, S.checklistErrors(6))));
    expect(
      m.notes,
      contains(S.checklistBias(ModelEval.current.checklistBiasFor(PoseDelegate.cpu, twoView: true))),
    );
    expect(m.quality, contains((S.poseDelegateLabel, S.poseDelegateValue(r.provenance))));
    expect(m.notes, contains(S.lessCutoffCitation));
    final pdf = await buildReportPdf(m, _fonts());
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(_pages(pdf), 2);
    expect(m.fileName, 'landing-screen-S001.pdf');
  });

  test('a checklist review is also recorded in the generated two-page report', () async {
    final input = readJson('$goldenDir/near_left.json.gz')['input']! as Map<String, Object?>;
    final result = resultOf(await runReal(input));
    final report = ReportModel.from(result, generatedAt: at);
    expect(report.notes, contains('${S.reviewFramesTitle}. ${S.checklistReviewBody(result)}'));
    expect(report.facts, contains((S.reportEstimate, ExpectedScore.of(result).line)));
    expect(_pages(await buildReportPdf(report, _fonts())), report.pageCount);
  });

  test('below the cut-off: state and range in the report', () async {
    final r = await _result(DemoTrial.d);
    final m = ReportModel.from(r, generatedAt: at);
    final want = ExpectedScore.of(r);
    expect(m.state, want.state);
    expect(m.resultLabel, want.stateText);
    expect(m.facts, contains((S.reportEstimate, want.line)));
    expect(_pages(await buildReportPdf(m, _fonts())), 2);
  });

  test('single view: checklist only, no estimate, no drivers, under-count stated', () async {
    final m = ReportModel.from(await _result(DemoTrial.b), generatedAt: at);
    expect(m.state, ScoreState.checklistOnly);
    expect(m.resultLabel, S.stateChecklistOnly);
    expect(m.facts.map((f) => f.$1), isNot(contains(S.reportEstimate)));
    expect(m.drivers, isEmpty);
    expect(
      m.notes,
      contains(S.checklistBias(ModelEval.current.checklistBiasFor(PoseDelegate.cpu, twoView: false))),
    );
    expect(_pages(await buildReportPdf(m, _fonts())), 2);
  });

  test('failed trial: one page with what failed and how to re-record', () async {
    final c = ReportModel.from(await _result(DemoTrial.c), generatedAt: at);
    expect(c.failure!.title, S.failQualityTitle);
    // The feet drop out on both cameras.
    expect(c.failure!.details, hasLength(2));
    expect(c.failure!.details, everyElement(startsWith('Feet')));
    expect(c.failure!.tips, S.failQualityTips);
    expect(c.lessRows, isEmpty);
    expect(_pages(await buildReportPdf(c, _fonts())), 1);

    final e = ReportModel.from(await _result(DemoTrial.e), generatedAt: at);
    expect(e.failure!.title, S.failLandingTitle);
    expect(e.failure!.tips, S.failLandingTips);
  });

  test('every failure kind: the report says what the results screen says, with the code', () async {
    final c = await _result(DemoTrial.c);
    ScreeningResult failedWith(QualityReasonCode reason, String code) => ScreeningResult(
      id: c.id,
      createdAt: c.createdAt,
      config: c.config,
      input: c.input,
      pose: c.pose,
      quality: c.quality.withReason(reason, code: code),
      score: c.score,
      timings: c.timings,
      provenance: c.provenance,
    );
    final want = {
      QualityReasonCode.videoUnreadable: (S.failVideoTitle, S.failVideoBody, S.failVideoTips),
      QualityReasonCode.decodeFailed: (S.failDecodeTitle, S.failDecodeBody, S.failDecodeTips),
      QualityReasonCode.noPose: (S.failNoPoseTitle, S.failNoPoseBody, S.failNoPoseTips),
      QualityReasonCode.syncUnresolved: (S.failSyncTitle, S.failSyncBody, S.failSyncTips),
      QualityReasonCode.degenerateGeometry: (S.failGeometryTitle, S.failGeometryBody, S.failGeometryTips),
    };
    for (final MapEntry(key: reason, value: (title, body, tips)) in want.entries) {
      final m = ReportModel.from(failedWith(reason, 'CODE_X'), generatedAt: at);
      expect(m.failure!.title, title, reason: '$reason');
      expect(m.failure!.body, body, reason: '$reason');
      expect(m.resultBody, body, reason: '$reason');
      expect(m.failure!.tips, tips, reason: '$reason');
      expect(m.failure!.details, contains(S.failCode('CODE_X', null)), reason: '$reason');
      expect(_pages(await buildReportPdf(m, _fonts())), 1, reason: '$reason');
    }
    final overlap = ReportModel.from(
      failedWith(QualityReasonCode.syncUnresolved, 'LANDING_SYNC_NO_OVERLAP'),
      generatedAt: at,
    );
    expect(overlap.failure!.body, S.failSyncOverlapBody);
  });

  test('report wording passes the vocabulary rule and has no probability or confidence band', () async {
    final banned = RegExp(
      r'predict|diagnos|will get injured|injury probability|probabilit|confidence: |calibrated',
      caseSensitive: false,
    );
    for (final t in DemoTrial.values) {
      final m = ReportModel.from(await _result(t), generatedAt: at);
      final words = [
        m.resultLabel,
        m.resultBody,
        ...m.notes,
        for (final f in m.facts) ...[f.$1, f.$2],
        for (final d in m.drivers) d.sentence,
        ...?m.failure?.details,
        ...?m.failure?.tips,
      ];
      for (final w in words) {
        expect(banned.hasMatch(w), isFalse, reason: w);
      }
    }
  });
}
