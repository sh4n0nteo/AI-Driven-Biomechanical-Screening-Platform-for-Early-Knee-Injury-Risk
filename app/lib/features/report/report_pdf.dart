/// Renders a [ReportModel] to A4 PDF bytes with the `pdf` package, entirely
/// in the browser. Fonts are the app's bundled Inter and JetBrains Mono, so
/// nothing is fetched and every glyph (≥, °, –) is covered.
library;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../design_system/tokens.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import 'report_model.dart';

class ReportFonts {
  const ReportFonts({
    required this.regular,
    required this.medium,
    required this.semibold,
    required this.mono,
  });

  /// Loads the bundled font files (same-origin assets, already in the app).
  static Future<ReportFonts> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    Future<pw.Font> font(String path) async => pw.Font.ttf(await b.load(path));
    return ReportFonts(
      regular: await font('assets/fonts/inter/Inter-Regular.ttf'),
      medium: await font('assets/fonts/inter/Inter-Medium.ttf'),
      semibold: await font('assets/fonts/inter/Inter-SemiBold.ttf'),
      mono: await font('assets/fonts/jetbrains_mono/JetBrainsMono-Regular.ttf'),
    );
  }

  final pw.Font regular;
  final pw.Font medium;
  final pw.Font semibold;
  final pw.Font mono;
}

/// Paper is paper: the report always uses the light palette.
const _palette = AppPalette.light;
PdfColor _c(Color c) => PdfColor.fromInt(c.toARGB32());

Future<Uint8List> buildReportPdf(ReportModel m, ReportFonts f) async {
  final ink = _c(_palette.textPrimary);
  final muted = _c(_palette.textSecondary);
  final rule = _c(_palette.border);
  final subtle = _c(_palette.subtle);
  final elevated = _c(_palette.elevated);

  pw.TextStyle text(double size, {pw.Font? font, PdfColor? color, double? height}) =>
      pw.TextStyle(font: font ?? f.regular, fontSize: size, color: color ?? ink, lineSpacing: height ?? 2);
  final label = pw.TextStyle(font: f.mono, fontSize: 7, color: muted, letterSpacing: 0.6);

  pw.Widget section(String title, pw.Widget body) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.SizedBox(height: 14),
      pw.Text(title.toUpperCase(), style: label),
      pw.SizedBox(height: 6),
      body,
    ],
  );

  pw.Widget header(int page) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(S.productName.toUpperCase(), style: label),
                pw.SizedBox(height: 2),
                pw.Text(S.reportTitle, style: text(16, font: f.semibold)),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text('${S.trialContext(m.trialId)} · ${m.trialName}', style: text(9, font: f.medium)),
              pw.Text(
                m.when,
                style: text(8, font: f.mono, color: muted),
              ),
            ],
          ),
        ],
      ),
      if (m.isDemo) ...[
        pw.SizedBox(height: 6),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          color: _c(_palette.inverseBg),
          child: pw.Text(
            S.reportDemoStamp,
            style: text(7.5, font: f.medium, color: _c(_palette.inverseText)),
          ),
        ),
      ],
      pw.SizedBox(height: 8),
      pw.Divider(color: ink, thickness: 0.8, height: 1),
    ],
  );

  pw.Widget footer(int page) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Divider(color: rule, thickness: 0.5, height: 1),
      pw.SizedBox(height: 4),
      pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(S.reportGenerated(m.when), style: text(7, color: muted)),
          ),
          pw.Text(
            S.reportPage(page, m.pageCount),
            style: text(7, font: f.mono, color: muted),
          ),
        ],
      ),
    ],
  );

  final disclaimer = pw.Container(
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      color: subtle,
      border: pw.Border(left: pw.BorderSide(color: _c(_palette.borderStrong), width: 2)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(S.disclaimerTitle, style: text(8.5, font: f.semibold)),
        pw.SizedBox(height: 2),
        pw.Text(S.disclaimerBody, style: text(8, color: muted)),
      ],
    ),
  );

  final verdict = _verdictBlock(m, f, text);

  final facts = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      for (final (k, v) in m.facts)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 90,
                child: pw.Text(k, style: text(8.5, color: muted)),
              ),
              pw.Expanded(
                child: pw.Text(v, style: text(8.5, font: f.medium)),
              ),
            ],
          ),
        ),
      for (final n in m.notes)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 3),
          child: pw.Text(n, style: text(8, color: muted)),
        ),
    ],
  );

  pw.Widget numbered(List<String> lines) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      for (final (i, line) in lines.indexed)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(width: 16, child: pw.Text((i + 1).toString().padLeft(2, '0'), style: label)),
              pw.Expanded(child: pw.Text(line, style: text(8.5))),
            ],
          ),
        ),
    ],
  );

  final drivers = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      for (final (i, d) in m.drivers.indexed)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.SizedBox(
                width: 14,
                child: pw.Text(
                  '${i + 1}',
                  style: text(8, font: f.mono, color: muted),
                ),
              ),
              pw.Expanded(
                flex: 5,
                child: pw.Text(
                  '${d.sentence} (${d.value}${d.unit == S.unitDegrees ? '' : ' '}${d.unit})',
                  style: text(8.5),
                ),
              ),
              pw.SizedBox(width: 8),
              // Bar from a centre line: right = toward elevated, left = toward
              // not flagged. Direction and the signed number carry the meaning,
              // not the colour.
              pw.Expanded(
                flex: 3,
                child: pw.SizedBox(
                  height: 6,
                  child: pw.LayoutBuilder(
                    builder: (context, c) {
                      final half = c!.maxWidth / 2;
                      final w = half * d.share;
                      return pw.Stack(
                        children: [
                          pw.Positioned(
                            left: 0,
                            top: 0,
                            child: pw.Container(width: c.maxWidth, height: 6, color: subtle),
                          ),
                          pw.Positioned(
                            left: d.raisesEstimate ? half : half - w,
                            top: 0,
                            child: pw.Container(
                              width: w,
                              height: 6,
                              color: d.raisesEstimate ? elevated : _c(_palette.markNeutral),
                            ),
                          ),
                          pw.Positioned(
                            left: half - 0.25,
                            top: -1,
                            child: pw.Container(width: 0.5, height: 8, color: ink),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              pw.SizedBox(
                width: 40,
                child: pw.Text(
                  '${d.raisesEstimate ? '+' : '−'}${d.attribution.abs().toStringAsFixed(2)}',
                  textAlign: pw.TextAlign.right,
                  style: text(8, font: f.mono, color: d.raisesEstimate ? elevated : muted),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  final quality = pw.Wrap(
    spacing: 18,
    runSpacing: 6,
    children: [
      for (final (k, v) in m.quality)
        pw.SizedBox(
          width: 160,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(k, style: text(7.5, color: muted)),
              pw.Text(v, style: text(8.5, font: f.mono)),
            ],
          ),
        ),
    ],
  );

  final doc = pw.Document(
    title: '${S.reportTitle} ${m.trialId}',
    author: S.productName,
    creator: S.productName,
    theme: pw.ThemeData.withFont(base: f.regular, bold: f.semibold),
  );

  pw.Page page(int n, List<pw.Widget> body) => pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 32),
    build: (context) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [header(n), ...body, pw.Spacer(), footer(n)],
    ),
  );

  final failure = m.failure;
  doc.addPage(
    page(1, [
      section(S.reportResult, verdict),
      pw.SizedBox(height: 8),
      pw.Text(m.resultBody, style: text(9.5)),
      pw.SizedBox(height: 8),
      facts,
      if (failure != null) ...[
        section(failure.detailTitle, numbered(failure.details)),
        section(S.failHowToRecord, numbered(failure.tips)),
      ],
      if (m.drivers.isNotEmpty) section(S.driversTitle, drivers),
      section(S.reportQuality, quality),
      pw.SizedBox(height: 14),
      disclaimer,
    ]),
  );

  if (m.lessRows.isNotEmpty) {
    doc.addPage(
      page(2, [
        section(S.reportChecklist, _lessTable(m, f, text, label)),
        pw.SizedBox(height: 10),
        pw.Text(S.reportChecklistNote, style: text(7.5, color: muted)),
        pw.SizedBox(height: 14),
        disclaimer,
      ]),
    );
  }
  return doc.save();
}

typedef _Text = pw.TextStyle Function(double size, {pw.Font? font, PdfColor? color, double? height});

/// The result as a block with a drawn glyph and a text label, matching the
/// app (D-018): solid hue above the cut-off, neutral fill below, heavy
/// outline when inconclusive, hairline for checklist only, light outline for
/// unable to assess.
pw.Widget _verdictBlock(ReportModel m, ReportFonts f, _Text text) {
  final (PdfColor bg, PdfColor fg, pw.Border? border) = switch (m.state) {
    ScoreState.aboveCutoff => (_c(_palette.elevatedSolid), _c(_palette.onElevatedSolid), null),
    ScoreState.belowCutoff => (_c(_palette.subtle), _c(_palette.textPrimary), null),
    ScoreState.inconclusive => (
      _c(_palette.surface),
      _c(_palette.textPrimary),
      pw.Border.all(color: _c(_palette.textPrimary), width: 1.6),
    ),
    ScoreState.checklistOnly => (
      _c(_palette.surface),
      _c(_palette.textSecondary),
      pw.Border.all(color: _c(_palette.border), width: 0.6),
    ),
    ScoreState.unableToAssess => (
      _c(_palette.surface),
      _c(_palette.textPrimary),
      pw.Border.all(color: _c(_palette.borderStrong), width: 0.8),
    ),
  };
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: pw.BoxDecoration(color: bg, border: border),
    child: pw.Row(
      children: [
        _Glyph(_glyphFor(m.state), color: fg, size: 12),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.Text(
            m.resultLabel,
            style: text(12, font: f.semibold, color: fg),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _lessTable(ReportModel m, ReportFonts f, _Text text, pw.TextStyle label) {
  final muted = _c(_palette.textSecondary);
  pw.Widget cell(String s, {pw.TextStyle? style, pw.TextAlign align = pw.TextAlign.left}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
    child: pw.Text(s, style: style ?? text(8.5), textAlign: align),
  );
  pw.Widget state(ReportLessRow r) {
    final (glyph, words, color) = switch (r.state) {
      LessItemState.flagged => (_GlyphKind.alert, S.lessFlagged, _c(_palette.elevated)),
      LessItemState.notFlagged => (_GlyphKind.check, S.lessNotFlagged, muted),
      LessItemState.notMeasurable => (_GlyphKind.minus, S.lessNotMeasurable, muted),
    };
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
      child: pw.Row(
        children: [
          _Glyph(glyph, color: color, size: 8),
          pw.SizedBox(width: 4),
          pw.Flexible(
            child: pw.Text(
              r.estimated ? '$words (${S.lessEstimated.toLowerCase()})' : words,
              style: text(8.5, font: r.state == LessItemState.flagged ? f.medium : f.regular, color: color),
            ),
          ),
        ],
      ),
    );
  }

  return pw.Table(
    columnWidths: const {
      0: pw.FixedColumnWidth(22),
      1: pw.FlexColumnWidth(5),
      2: pw.FlexColumnWidth(4),
      3: pw.FixedColumnWidth(38),
      4: pw.FixedColumnWidth(84),
    },
    border: pw.TableBorder(horizontalInside: pw.BorderSide(color: _c(_palette.border), width: 0.5)),
    children: [
      pw.TableRow(
        decoration: pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _c(_palette.textPrimary), width: 0.8)),
        ),
        children: [
          cell('#', style: label),
          cell(S.reportColItem.toUpperCase(), style: label),
          cell(S.reportColResult.toUpperCase(), style: label),
          cell(S.reportColPoints.toUpperCase(), style: label, align: pw.TextAlign.right),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 8),
            child: cell(S.reportColStatus.toUpperCase(), style: label),
          ),
        ],
      ),
      for (final r in m.lessRows)
        pw.TableRow(
          children: [
            cell(
              r.number.toString().padLeft(2, '0'),
              style: text(8, font: f.mono, color: muted),
            ),
            cell(r.name),
            state(r),
            cell(
              '${r.points}',
              style: text(8.5, font: f.mono),
              align: pw.TextAlign.right,
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 8),
              child: cell(r.status, style: text(8, color: muted)),
            ),
          ],
        ),
    ],
  );
}

enum _GlyphKind { alert, check, dashed, minus, range, list }

_GlyphKind _glyphFor(ScoreState s) => switch (s) {
  ScoreState.aboveCutoff => _GlyphKind.alert,
  ScoreState.belowCutoff => _GlyphKind.check,
  ScoreState.inconclusive => _GlyphKind.range,
  ScoreState.checklistOnly => _GlyphKind.list,
  ScoreState.unableToAssess => _GlyphKind.dashed,
};

/// Line icons drawn as vectors, matching the app's Lucide glyphs.
class _Glyph extends pw.StatelessWidget {
  _Glyph(this.kind, {required this.color, required this.size});

  final _GlyphKind kind;
  final PdfColor color;
  final double size;

  @override
  pw.Widget build(pw.Context context) => pw.SizedBox(
    width: size,
    height: size,
    child: pw.CustomPaint(
      size: PdfPoint(size, size),
      painter: (canvas, s) {
        final r = s.x / 2 - 0.6;
        final cx = s.x / 2;
        final cy = s.y / 2;
        canvas
          ..setStrokeColor(color)
          ..setLineWidth(size / 11)
          ..setLineCap(PdfLineCap.round)
          ..setLineJoin(PdfLineJoin.round);
        if (kind == _GlyphKind.dashed) canvas.setLineDashPattern([1.6, 1.4]);
        if (kind != _GlyphKind.check && kind != _GlyphKind.range && kind != _GlyphKind.list) {
          canvas
            ..drawEllipse(cx, cy, r, r)
            ..strokePath();
        }
        canvas.setLineDashPattern();
        switch (kind) {
          case _GlyphKind.alert:
            canvas
              ..moveTo(cx, cy + r * 0.5)
              ..lineTo(cx, cy - r * 0.05)
              ..moveTo(cx, cy - r * 0.45)
              ..lineTo(cx, cy - r * 0.46)
              ..strokePath();
          case _GlyphKind.check:
            canvas
              ..moveTo(cx - r * 0.8, cy)
              ..lineTo(cx - r * 0.25, cy - r * 0.55)
              ..lineTo(cx + r * 0.85, cy + r * 0.6)
              ..strokePath();
          case _GlyphKind.minus:
            canvas
              ..moveTo(cx - r * 0.45, cy)
              ..lineTo(cx + r * 0.45, cy)
              ..strokePath();
          // Two-way arrow (Lucide arrow-left-right): the range spans the cut-off.
          case _GlyphKind.range:
            final a = r * 0.45;
            canvas
              ..moveTo(cx - r, cy + a)
              ..lineTo(cx + r, cy + a)
              ..moveTo(cx + r - a, cy + a * 2)
              ..lineTo(cx + r, cy + a)
              ..lineTo(cx + r - a, cy)
              ..moveTo(cx + r, cy - a)
              ..lineTo(cx - r, cy - a)
              ..moveTo(cx - r + a, cy)
              ..lineTo(cx - r, cy - a)
              ..lineTo(cx - r + a, cy - a * 2)
              ..strokePath();
          // Three lines with ticks (Lucide list-checks): checklist only.
          case _GlyphKind.list:
            for (final dy in [r * 0.6, 0.0, -r * 0.6]) {
              canvas
                ..moveTo(cx - r * 0.2, cy + dy)
                ..lineTo(cx + r, cy + dy);
            }
            canvas
              ..moveTo(cx - r, cy + r * 0.6)
              ..lineTo(cx - r * 0.75, cy + r * 0.4)
              ..lineTo(cx - r * 0.4, cy + r * 0.85)
              ..moveTo(cx - r, cy)
              ..lineTo(cx - r * 0.75, cy - r * 0.2)
              ..lineTo(cx - r * 0.4, cy + r * 0.25)
              ..strokePath();
          case _GlyphKind.dashed:
            break;
        }
      },
    ),
  );
}
