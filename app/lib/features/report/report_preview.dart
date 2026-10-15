import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import 'report_model.dart';

/// On-screen A4 preview of the report: the same [ReportModel] and the same
/// page structure as the PDF, drawn with Flutter widgets. Sheets are laid out
/// at 1 logical pixel per PDF point (595 x 842) and scaled to fit.
class ReportPreview extends StatelessWidget {
  const ReportPreview({super.key, required this.model});

  final ReportModel model;

  static const _pageWidth = 595.0;
  static const _pageHeight = 842.0;

  @override
  Widget build(BuildContext context) {
    final m = model;
    return LayoutBuilder(
      builder: (context, c) {
        final scale = (c.maxWidth / _pageWidth).clamp(0.3, 1.4);
        Widget sheet(int page, List<Widget> body) => Padding(
          padding: const EdgeInsets.only(bottom: Space.x6),
          child: Semantics(
            label: S.reportPage(page, m.pageCount),
            child: Center(
              child: SizedBox(
                width: _pageWidth * scale,
                height: _pageHeight * scale,
                child: FittedBox(
                  child: _Sheet(model: m, page: page, body: body),
                ),
              ),
            ),
          ),
        );

        final failure = m.failure;
        return Column(
          children: [
            sheet(1, [
              _Section(S.reportResult, _VerdictBlock(model: m)),
              const SizedBox(height: 8),
              Text(m.resultBody, style: _t(9.5)),
              const SizedBox(height: 8),
              _Facts(model: m),
              if (failure != null) ...[
                _Section(failure.detailTitle, _Numbered(failure.details)),
                _Section(S.failHowToRecord, _Numbered(failure.tips)),
              ],
              if (m.drivers.isNotEmpty) _Section(S.driversTitle, _Drivers(model: m)),
              _Section(S.reportQuality, _Quality(model: m)),
              const SizedBox(height: 14),
              const _Disclaimer(),
            ]),
            if (m.lessRows.isNotEmpty)
              sheet(2, [
                _Section(S.reportChecklist, _LessTable(model: m)),
                const SizedBox(height: 10),
                Text(S.reportChecklistNote, style: _t(7.5, color: _p.textSecondary)),
                const SizedBox(height: 14),
                const _Disclaimer(),
              ]),
          ],
        );
      },
    );
  }
}

/// Paper is paper: the report is always on the light palette.
const _p = AppPalette.light;

TextStyle _t(double size, {FontWeight weight = FontWeight.w400, Color? color, String? family}) => TextStyle(
  fontFamily: family ?? 'Inter',
  fontSize: size,
  fontWeight: weight,
  color: color ?? _p.textPrimary,
  height: 1.35,
);

TextStyle get _label => _t(
  7,
  family: 'JetBrainsMono',
  color: _p.textSecondary,
  weight: FontWeight.w500,
).copyWith(letterSpacing: 0.6);

class _Sheet extends StatelessWidget {
  const _Sheet({required this.model, required this.page, required this.body});

  final ReportModel model;
  final int page;
  final List<Widget> body;

  @override
  Widget build(BuildContext context) {
    final m = model;
    return Container(
      width: ReportPreview._pageWidth,
      height: ReportPreview._pageHeight,
      padding: const EdgeInsets.fromLTRB(40, 36, 40, 32),
      decoration: BoxDecoration(
        color: _p.surface,
        border: Border.all(color: context.palette.border),
        boxShadow: [BoxShadow(color: context.palette.shadow, blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: DefaultTextStyle(
        style: _t(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(S.productName.toUpperCase(), style: _label),
                      const SizedBox(height: 2),
                      Text(S.reportTitle, style: _t(16, weight: FontWeight.w600)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${S.trialContext(m.trialId)} · ${m.trialName}',
                      style: _t(9, weight: FontWeight.w500),
                    ),
                    Text(
                      m.when,
                      style: _t(8, family: 'JetBrainsMono', color: _p.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
            if (m.isDemo) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  color: _p.inverseBg,
                  child: Text(
                    S.reportDemoStamp,
                    style: _t(7.5, weight: FontWeight.w500, color: _p.inverseText),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Container(height: 0.8, color: _p.textPrimary),
            ...body,
            const Spacer(),
            Container(height: 0.5, color: _p.border),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(S.reportGenerated(m.when), style: _t(7, color: _p.textSecondary)),
                ),
                Text(
                  S.reportPage(page, m.pageCount),
                  style: _t(7, family: 'JetBrainsMono', color: _p.textSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 14),
      Text(title.toUpperCase(), style: _label),
      const SizedBox(height: 6),
      child,
    ],
  );
}

class _VerdictBlock extends StatelessWidget {
  const _VerdictBlock({required this.model});

  final ReportModel model;

  @override
  Widget build(BuildContext context) {
    // Same distinctions as the app's RiskStyle (D-018): solid hue above the
    // cut-off, neutral fill below, heavy outline when inconclusive, hairline
    // for checklist only, light outline for unable to assess.
    final (Color bg, Color fg, IconData icon, Border? border) = switch (model.state) {
      ScoreState.aboveCutoff => (_p.elevatedSolid, _p.onElevatedSolid, AppIcons.elevated, null),
      ScoreState.belowCutoff => (_p.subtle, _p.textPrimary, AppIcons.typical, null),
      ScoreState.inconclusive => (
        _p.surface,
        _p.textPrimary,
        AppIcons.inconclusive,
        Border.all(color: _p.textPrimary, width: 1.6),
      ),
      ScoreState.checklistOnly => (
        _p.surface,
        _p.textSecondary,
        AppIcons.checklistOnly,
        Border.all(color: _p.border, width: 0.6),
      ),
      ScoreState.unableToAssess => (
        _p.surface,
        _p.textPrimary,
        AppIcons.insufficient,
        Border.all(color: _p.borderStrong, width: 0.8),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: bg, border: border),
      child: Row(
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              model.resultLabel,
              style: _t(12, weight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.model});

  final ReportModel model;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (k, v) in model.facts)
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 90,
                child: Text(k, style: _t(8.5, color: _p.textSecondary)),
              ),
              Expanded(
                child: Text(v, style: _t(8.5, weight: FontWeight.w500)),
              ),
            ],
          ),
        ),
      for (final n in model.notes)
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(n, style: _t(8, color: _p.textSecondary)),
        ),
    ],
  );
}

class _Numbered extends StatelessWidget {
  const _Numbered(this.lines);

  final List<String> lines;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, line) in lines.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 16, child: Text((i + 1).toString().padLeft(2, '0'), style: _label)),
              Expanded(child: Text(line, style: _t(8.5))),
            ],
          ),
        ),
    ],
  );
}

class _Drivers extends StatelessWidget {
  const _Drivers({required this.model});

  final ReportModel model;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, d) in model.drivers.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(
            children: [
              SizedBox(
                width: 14,
                child: Text(
                  '${i + 1}',
                  style: _t(8, family: 'JetBrainsMono', color: _p.textSecondary),
                ),
              ),
              Expanded(
                flex: 5,
                child: Text(
                  '${d.sentence} (${d.value}${d.unit == S.unitDegrees ? '' : ' '}${d.unit})',
                  style: _t(8.5),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: LayoutBuilder(
                  builder: (context, c) {
                    final half = c.maxWidth / 2;
                    final w = half * d.share;
                    return SizedBox(
                      height: 8,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 1,
                            height: 6,
                            child: ColoredBox(color: _p.subtle),
                          ),
                          Positioned(
                            left: d.raisesEstimate ? half : half - w,
                            width: w,
                            top: 1,
                            height: 6,
                            child: ColoredBox(color: d.raisesEstimate ? _p.elevated : _p.markNeutral),
                          ),
                          Positioned(
                            left: half - 0.25,
                            width: 0.5,
                            top: 0,
                            height: 8,
                            child: ColoredBox(color: _p.textPrimary),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '${d.raisesEstimate ? '+' : '−'}${d.attribution.abs().toStringAsFixed(2)}',
                  textAlign: TextAlign.right,
                  style: _t(
                    8,
                    family: 'JetBrainsMono',
                    color: d.raisesEstimate ? _p.elevated : _p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _Quality extends StatelessWidget {
  const _Quality({required this.model});

  final ReportModel model;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 18,
    runSpacing: 6,
    children: [
      for (final (k, v) in model.quality)
        SizedBox(
          width: 160,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k, style: _t(7.5, color: _p.textSecondary)),
              Text(v, style: _t(8.5, family: 'JetBrainsMono')),
            ],
          ),
        ),
    ],
  );
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) => Container(
    key: Disclaimer.testKey,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: _p.subtle,
      border: Border(left: BorderSide(color: _p.borderStrong, width: 2)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(S.disclaimerTitle, style: _t(8.5, weight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(S.disclaimerBody, style: _t(8, color: _p.textSecondary)),
      ],
    ),
  );
}

class _LessTable extends StatelessWidget {
  const _LessTable({required this.model});

  final ReportModel model;

  @override
  Widget build(BuildContext context) {
    Widget cell(String s, {TextStyle? style, TextAlign align = TextAlign.left}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 3),
      child: Text(s, style: style ?? _t(8.5), textAlign: align),
    );
    Widget state(ReportLessRow r) {
      final (icon, words, color) = switch (r.state) {
        LessItemState.flagged => (AppIcons.lessFlagged, S.lessFlagged, _p.elevated),
        LessItemState.notFlagged => (AppIcons.lessNotFlagged, S.lessNotFlagged, _p.textSecondary),
        LessItemState.notMeasurable => (AppIcons.lessNotMeasurable, S.lessNotMeasurable, _p.textSecondary),
      };
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 3),
        child: Row(
          children: [
            Icon(icon, size: 9, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                r.estimated ? '$words (${S.lessEstimated.toLowerCase()})' : words,
                style: _t(
                  8.5,
                  color: color,
                  weight: r.state == LessItemState.flagged ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Table(
      columnWidths: const {
        0: FixedColumnWidth(22),
        1: FlexColumnWidth(5),
        2: FlexColumnWidth(4),
        3: FixedColumnWidth(38),
        4: FixedColumnWidth(84),
      },
      border: TableBorder(horizontalInside: BorderSide(color: _p.border, width: 0.5)),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: _p.textPrimary, width: 0.8)),
          ),
          children: [
            cell('#', style: _label),
            cell(S.reportColItem.toUpperCase(), style: _label),
            cell(S.reportColResult.toUpperCase(), style: _label),
            cell(S.reportColPoints.toUpperCase(), style: _label, align: TextAlign.right),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: cell(S.reportColStatus.toUpperCase(), style: _label),
            ),
          ],
        ),
        for (final r in model.lessRows)
          TableRow(
            children: [
              cell(
                r.number.toString().padLeft(2, '0'),
                style: _t(8, family: 'JetBrainsMono', color: _p.textSecondary),
              ),
              cell(r.name),
              state(r),
              cell(
                '${r.points}',
                style: _t(8.5, family: 'JetBrainsMono'),
                align: TextAlign.right,
              ),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: cell(r.status, style: _t(8, color: _p.textSecondary)),
              ),
            ],
          ),
      ],
    );
  }
}
