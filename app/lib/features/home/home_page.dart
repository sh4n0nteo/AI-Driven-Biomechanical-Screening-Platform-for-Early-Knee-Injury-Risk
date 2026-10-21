import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/build_info.dart';
import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/session.dart';
import '../../app/shell.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../session/session_table.dart';

/// Home shows the latest trials; the Session page shows them all.
const homeSessionRows = 5;

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final session = ref.watch(sessionProvider);
    final pipeline = ref.watch(pipelineProvider);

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
              child: Text(S.homeTitle, style: TypeScale.display.copyWith(color: p.textPrimary)),
            ),
            const SizedBox(height: Space.x2),
            RevealIn.slot(
              1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Text(S.homeSubtitle, style: TypeScale.bodyLarge.copyWith(color: p.textSecondary)),
              ),
            ),
            const SizedBox(height: Space.x6),
            RevealIn.slot(
              2,
              child: Wrap(
                spacing: Space.x3,
                runSpacing: Space.x3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppButton.primary(
                    label: S.startScreening,
                    leadingIcon: AppIcons.newScreening,
                    onPressed: () => context.go(Routes.newScreening),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(AppIcons.lock, size: 15, color: p.textSecondary),
                      const SizedBox(width: Space.x2),
                      Flexible(
                        child: Text(
                          S.privacyStatement,
                          style: TypeScale.small.copyWith(color: p.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.x12),
            const RevealIn.slot(3, child: SectionHeading(S.homeSessionTitle, index: 1)),
            const SizedBox(height: Space.x3),
            if (session.isEmpty)
              RevealIn.slot(
                4,
                child: EmptyState(
                  icon: AppIcons.session,
                  title: S.emptySessionTitle,
                  body: S.emptySessionBody,
                  action: AppButton(
                    label: S.startScreening,
                    leadingIcon: AppIcons.newScreening,
                    onPressed: () => context.go(Routes.newScreening),
                  ),
                ),
              )
            else ...[
              RevealIn.slot(4, child: SessionTable(results: session.take(homeSessionRows).toList())),
              if (session.length > homeSessionRows) ...[
                const SizedBox(height: Space.x2),
                RevealIn.slot(
                  4,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton.ghost(
                      label: S.viewAllTrials(session.length),
                      trailingIcon: AppIcons.chevronRight,
                      onPressed: () => context.go(Routes.session),
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: Space.x3),
            const RevealIn.slot(5, child: InlineBanner(text: S.sessionNotSaved)),
            const SizedBox(height: Space.x12),
            // The footer is the seventh block: it enters with the sixth (D-033).
            RevealIn.slot(
              6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(color: p.border),
                  const SizedBox(height: Space.x4),
                  Wrap(
                    spacing: Space.x6,
                    runSpacing: Space.x2,
                    children: [
                      _FooterItem(S.footerVersion, appVersion),
                      _FooterItem(S.buildLabel, buildLabelFor(ref.watch(buildIdProvider))),
                      _FooterItem(S.footerModel, pipeline.modelVersion),
                      _FooterItem(S.rulesLabel, rulesVersion),
                      Text(S.researchPrototype, style: TypeScale.caption.copyWith(color: p.textSecondary)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterItem extends StatelessWidget {
  const _FooterItem(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: TextStyle(color: p.textSecondary),
          ),
          TextSpan(
            text: value,
            style: TextStyle(color: p.textPrimary),
          ),
        ],
      ),
      style: TypeScale.caption.tabular,
    );
  }
}
