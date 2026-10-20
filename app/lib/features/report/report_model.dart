/// Everything the A4 report shows, as plain strings and numbers. The
/// on-screen preview and the PDF both render this one model, so they cannot
/// drift apart.
library;

import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';

class ReportDriver {
  const ReportDriver({
    required this.sentence,
    required this.value,
    required this.unit,
    required this.attribution,
    required this.share,
  });

  final String sentence;
  final String value;
  final String unit;

  /// Signed contribution in score points (positive = raises the estimate).
  final double attribution;

  /// |attribution| relative to the largest one (0..1), for the bar length.
  final double share;

  bool get raisesEstimate => attribution > 0;
}

class ReportLessRow {
  const ReportLessRow({
    required this.number,
    required this.name,
    required this.state,
    required this.points,
    required this.status,
    required this.estimated,
    required this.words,
  });

  final int number;
  final String name;
  final LessItemState state;
  final int points;
  final String status;
  final bool estimated;

  /// The result column's words (lessRowWords: the state, why not assessed, the leg).
  final String words;
}

class ReportFailure {
  const ReportFailure({
    required this.title,
    required this.body,
    required this.detailTitle,
    required this.details,
    required this.tips,
  });

  final String title;
  final String body;
  final String detailTitle;
  final List<String> details;
  final List<String> tips;
}

class ReportModel {
  const ReportModel({
    required this.trialId,
    required this.trialName,
    required this.when,
    required this.isDemo,
    required this.state,
    required this.resultLabel,
    required this.resultBody,
    required this.facts,
    required this.notes,
    required this.drivers,
    required this.lessRows,
    required this.failure,
    required this.quality,
    required this.fileName,
  });

  factory ReportModel.from(ScreeningResult r, {required DateTime generatedAt}) {
    final less = r.explanation?.less;
    final ranked = r.explanation?.ranked.take(5).toList() ?? const <Attribution>[];
    final maxAbs = ranked.isEmpty ? 1.0 : ranked.first.value.abs();
    final q = r.quality;
    final noLanding = q.reasons.contains(QualityReasonCode.landingNotDetected);
    final tooLow = q.reasons.contains(QualityReasonCode.dropTooSmall);
    final oneFoot = r.oneFootLanding;
    String secs(int frame) => (frame / q.fps).toStringAsFixed(2);

    return ReportModel(
      trialId: r.id,
      trialName: trialLabel(r),
      when: dateTime(generatedAt),
      isDemo: r.provenance.isDemo,
      state: r.state,
      resultLabel: stateLabel(r.state),
      resultBody: r.state == ScoreState.unableToAssess
          ? (tooLow ? S.failDropBody : (noLanding ? S.failLandingBody : S.failQualityBody))
          : stateBodyFor(r),
      facts: [
        if (r.score.hasEstimate) (S.reportEstimate, scoreText(r.score)),
        (S.captureLabel, S.captureName(r.config)),
        // One foot (D-033): the flagged items, never a total.
        if (less != null)
          (
            S.reportChecklist,
            oneFoot != null ? S.lessFlaggedItems(flaggedNumbers(less)) : S.checklistErrors(less.score),
          ),
        if (less != null && less.isPartial)
          (S.reportMeasurableItems, S.lessMeasurableLine(less.measurableCount)),
      ],
      notes: [
        if (oneFoot != null) ...[
          '${S.oneFootTitle(oneFoot)}. ${S.oneFootBody}',
          '${S.failHowToRecord}: ${S.oneFootTips.join(' ')}',
        ],
        if (less != null && oneFoot == null) S.checklistBias(checklistBiasFor(r)),
        if (less != null) S.lessCutoffCitation,
        if (r.config == CaptureConfig.singleViewFrontal && less != null) S.singleViewNote,
      ],
      drivers: [
        for (final a in ranked)
          () {
            final (value, unit) = attributionValue(a);
            return ReportDriver(
              sentence: attributionSentence(a),
              value: value,
              unit: unit,
              attribution: a.value,
              share: maxAbs == 0 ? 0 : a.value.abs() / maxAbs,
            );
          }(),
      ],
      lessRows: [
        if (less != null)
          for (final row in less.items)
            ReportLessRow(
              number: row.item.number,
              name: S.lessItems[row.item.number - 1],
              state: row.state,
              points: row.points,
              status: S.tagLabel(row.item.source),
              estimated: row.basis == MeasurementBasis.estimated && row.state != LessItemState.notMeasurable,
              words: lessRowWords(row),
            ),
      ],
      failure: r.state != ScoreState.unableToAssess
          ? null
          : ReportFailure(
              title: tooLow ? S.failDropTitle : (noLanding ? S.failLandingTitle : S.failQualityTitle),
              body: tooLow ? S.failDropBody : (noLanding ? S.failLandingBody : S.failQualityBody),
              detailTitle: noLanding || tooLow ? S.failWhatChecked : S.failWhatFailed,
              details: noLanding || tooLow
                  ? S.failLandingChecks
                  : [
                      for (final s in q.spans)
                        '${S.failSpanTitle(S.jointGroup(s.group), S.cameraName(s.view))}: '
                            '${S.failSpanFrames(s.startFrame + 1, s.endFrame + 1, secs(s.startFrame), secs(s.endFrame))}. '
                            '${S.failSpanConfidence((s.minConfidence * 100).round(), (landmarkConfidenceGate * 100).round())}.',
                    ],
              tips: tooLow ? S.failDropTips : (noLanding ? S.failLandingTips : S.failQualityTips),
            ),
      quality: [
        (S.framesAnalysed, S.framesOf(q.framesAnalysed, q.framesTotal)),
        (S.frameRate, '${q.fps.toStringAsFixed(0)} ${S.unitFps}'),
        (S.landmarkConfidence, '${(q.minimumGroupConfidence * 100).round()}% (${S.reportLowestGroup})'),
        (S.processingTime, '${seconds(r.totalMs)} ${S.unitSeconds}'),
        (S.modelLabel, r.provenance.modelVersion),
        (S.rulesLabel, r.provenance.rulesVersion),
        (S.backendLabel, r.provenance.backend),
        (S.poseDelegateLabel, S.poseDelegateValue(r.provenance)),
        (S.versionLabel, appVersion),
      ],
      fileName: '${S.reportFileStem}-${r.id}.pdf',
    );
  }

  final String trialId;
  final String trialName;
  final String when;
  final bool isDemo;
  final ScoreState state;
  final String resultLabel;
  final String resultBody;

  /// Label-value pairs under the result (estimate and range, capture, video
  /// checklist).
  final List<(String, String)> facts;

  /// Sentences under the facts (checklist bias, cut-off citation, single view).
  final List<String> notes;
  final List<ReportDriver> drivers;
  final List<ReportLessRow> lessRows;
  final ReportFailure? failure;
  final List<(String, String)> quality;
  final String fileName;

  /// Page 2 (the checklist) exists only when the landing was scored.
  int get pageCount => lessRows.isEmpty ? 1 : 2;
}
