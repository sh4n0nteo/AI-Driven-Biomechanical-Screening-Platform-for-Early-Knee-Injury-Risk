import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/session.dart';
import '../../app/shell.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import 'session_table.dart';

/// Every trial screened in this tab. Memory only: the banner says so, and
/// clearing it is final because nothing was ever written anywhere.
class SessionPage extends ConsumerWidget {
  const SessionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final session = ref.watch(sessionProvider);
    int count(bool Function(ScreeningResult) test) => session.where(test).length;

    Future<void> confirmClear() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(S.clearSessionTitle),
          content: Text(S.clearSessionBody(session.length)),
          actions: [
            AppButton.ghost(label: S.cancel, onPressed: () => Navigator.of(context).pop(false)),
            AppButton.primary(
              label: S.clearSession,
              leadingIcon: AppIcons.trash,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (ok ?? false) ref.read(sessionProvider.notifier).clear();
    }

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
                spacing: Space.x4,
                runSpacing: Space.x3,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(S.sessionTitle, style: TypeScale.h1.copyWith(color: p.textPrimary)),
                        const SizedBox(height: Space.x1),
                        Text(S.sessionSubtitle, style: TypeScale.body.copyWith(color: p.textSecondary)),
                      ],
                    ),
                  ),
                  if (session.isNotEmpty)
                    AppButton(label: S.clearSession, leadingIcon: AppIcons.trash, onPressed: confirmClear),
                ],
              ),
            ),
            const SizedBox(height: Space.x6),
            const RevealIn.slot(1, child: InlineBanner(text: S.sessionNotSaved)),
            const SizedBox(height: Space.x6),
            if (session.isEmpty)
              RevealIn.slot(
                2,
                child: EmptyState(
                  icon: AppIcons.session,
                  title: S.emptySessionTitle,
                  body: S.emptySessionBody,
                  action: AppButton.primary(
                    label: S.startScreening,
                    leadingIcon: AppIcons.newScreening,
                    onPressed: () => context.go(Routes.newScreening),
                  ),
                ),
              )
            else ...[
              RevealIn.slot(
                2,
                child: AppCard(
                  child: Wrap(
                    spacing: Space.x10,
                    runSpacing: Space.x5,
                    children: [
                      Stat(label: S.sessionStatTrials, value: '${session.length}', count: session.length),
                      for (final (state, label) in [
                        (ScoreState.belowCutoff, S.sessionStatBelow),
                        (ScoreState.inconclusive, S.sessionStatInconclusive),
                        (ScoreState.aboveCutoff, S.sessionStatAbove),
                        (ScoreState.checklistOnly, S.sessionStatChecklistOnly),
                        (ScoreState.unableToAssess, S.sessionStatUnable),
                      ])
                        Stat(
                          label: label,
                          value: '${count((r) => r.state == state)}',
                          count: count((r) => r.state == state),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.x4),
              RevealIn.slot(3, child: SessionTable(results: session)),
            ],
          ],
        ),
      ),
    );
  }
}
