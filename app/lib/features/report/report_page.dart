import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/session.dart';
import '../../app/shell.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import 'report_model.dart';
import 'report_output.dart';
import 'report_pdf.dart';
import 'report_preview.dart';

/// A4 report for one trial: a preview, plus print and PDF download. The PDF
/// is built in this browser from the same model as the preview.
class ReportPage extends ConsumerWidget {
  const ReportPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(sessionProvider).where((r) => r.id == id).firstOrNull;
    if (result == null) {
      return ShellPage(
        child: EmptyState(
          icon: AppIcons.session,
          title: S.trialNotFoundTitle,
          body: S.trialNotFoundBody,
          action: AppButton.primary(label: S.backHome, onPressed: () => context.go(Routes.home)),
        ),
      );
    }
    return _ReportView(key: ValueKey(result.id), result: result);
  }
}

class _ReportView extends StatefulWidget {
  const _ReportView({super.key, required this.result});

  final ScreeningResult result;

  @override
  State<_ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<_ReportView> {
  // Fixed when the page opens, so the preview and the PDF show the same time.
  late final ReportModel _model = ReportModel.from(widget.result, generatedAt: DateTime.now());
  final ReportOutput _output = createReportOutput();
  Future<Uint8List>? _pdf;
  bool _busy = false;
  bool _printBlocked = false;

  Future<Uint8List> _bytes() => _pdf ??= ReportFonts.load().then((fonts) => buildReportPdf(_model, fonts));

  Future<void> _run(Future<void> Function(Uint8List pdf) action) async {
    setState(() => _busy = true);
    try {
      await action(await _bytes());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = widget.result;
    // Blocks enter in reading order each time the page is opened (D-033
    // addendum); rebuilds don't replay it.
    return ShellPage(
      child: Reveal(
        enabled: true,
        total: Reveal.pageTotal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RevealIn.slot(
              0,
              child: Wrap(
                spacing: Space.x3,
                runSpacing: Space.x3,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppButton.ghost(
                    label: S.reportBack,
                    leadingIcon: AppIcons.chevronLeft,
                    onPressed: () => context.go(Routes.resultsFor(r.id)),
                  ),
                  Wrap(
                    spacing: Space.x3,
                    runSpacing: Space.x2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (_busy)
                        Text(S.reportPreparing, style: TypeScale.small.copyWith(color: p.textSecondary)),
                      AppButton(
                        label: S.reportPrint,
                        leadingIcon: AppIcons.print,
                        onPressed: _busy
                            ? null
                            : () => _run((pdf) async {
                                final ok = await _output.print(pdf);
                                if (mounted) setState(() => _printBlocked = !ok);
                              }),
                      ),
                      AppButton.primary(
                        label: S.reportDownload,
                        leadingIcon: AppIcons.download,
                        onPressed: _busy
                            ? null
                            : () => _run((pdf) async => _output.download(pdf, _model.fileName)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.x4),
            if (_printBlocked) ...[
              const Callout(tone: CalloutTone.systemError, body: S.reportPrintBlocked),
              const SizedBox(height: Space.x4),
            ],
            const RevealIn.slot(1, child: InlineBanner(text: S.reportPreviewNote)),
            const SizedBox(height: Space.x6),
            RevealIn.slot(
              2,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ReportPreview(model: _model),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
