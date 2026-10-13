import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/routes.dart';
import '../../app/session.dart';
import '../../app/shell.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final session = ref.watch(sessionProvider);
    final pipeline = ref.watch(pipelineProvider);

    return ShellPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(S.homeTitle, style: TypeScale.display.copyWith(color: p.textPrimary)),
          const SizedBox(height: Space.x2),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Text(S.homeSubtitle, style: TypeScale.bodyLarge.copyWith(color: p.textSecondary)),
          ),
          const SizedBox(height: Space.x6),
          Wrap(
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
                    child: Text(S.privacyStatement, style: TypeScale.small.copyWith(color: p.textSecondary)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Space.x12),
          const SectionHeading(S.homeSessionTitle, index: 1),
          const SizedBox(height: Space.x3),
          if (session.isEmpty)
            EmptyState(
              icon: AppIcons.session,
              title: S.emptySessionTitle,
              body: S.emptySessionBody,
              action: AppButton(
                label: S.startScreening,
                leadingIcon: AppIcons.newScreening,
                onPressed: () => context.go(Routes.newScreening),
              ),
            )
          else
            _SessionTable(results: session),
          const SizedBox(height: Space.x3),
          const InlineBanner(text: S.sessionNotSaved),
          const SizedBox(height: Space.x12),
          Divider(color: p.border),
          const SizedBox(height: Space.x4),
          Wrap(
            spacing: Space.x6,
            runSpacing: Space.x2,
            children: [
              _FooterItem(S.footerVersion, appVersion),
              _FooterItem(S.footerModel, pipeline.modelVersion),
              _FooterItem(S.rulesLabel, rulesVersion),
              Text(S.researchPrototype, style: TypeScale.caption.copyWith(color: p.textSecondary)),
            ],
          ),
        ],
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

/// Session trials as a table on wide screens, stacked rows on narrow ones.
class _SessionTable extends StatelessWidget {
  const _SessionTable({required this.results});

  final List<ScreeningResult> results;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 720;
          Widget header() => Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.x5, vertical: Space.x3),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.border)),
            ),
            child: Row(
              children: [
                const Expanded(flex: 3, child: SectionLabel(S.homeColTrial)),
                if (wide) const Expanded(flex: 2, child: SectionLabel(S.homeColTime)),
                if (wide) const Expanded(flex: 2, child: SectionLabel(S.homeColCapture)),
                const Expanded(flex: 3, child: SectionLabel(S.homeColResult)),
                if (wide) const Expanded(child: SectionLabel(S.homeColLess)),
                if (wide) const Expanded(flex: 2, child: SectionLabel(S.homeColConfidence)),
              ],
            ),
          );
          return Column(
            children: [
              header(),
              for (final r in results) _SessionRow(result: r, wide: wide),
            ],
          );
        },
      ),
    );
  }
}

class _SessionRow extends StatefulWidget {
  const _SessionRow({required this.result, required this.wide});

  final ScreeningResult result;
  final bool wide;

  @override
  State<_SessionRow> createState() => _SessionRowState();
}

class _SessionRowState extends State<_SessionRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = widget.result;
    final cell = TypeScale.body.copyWith(color: p.textPrimary);
    final secondary = TypeScale.body.tabular.copyWith(color: p.textSecondary);
    final less = r.explanation?.less;
    void open() => context.go(Routes.resultsFor(r.id));

    final row = AnimatedContainer(
      duration: context.motion(Motion.fast),
      padding: const EdgeInsets.symmetric(horizontal: Space.x5, vertical: Space.x3),
      decoration: BoxDecoration(
        color: _hovered ? p.subtle : Colors.transparent,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.id, style: cell.tabular.copyWith(fontWeight: TypeScale.medium)),
                Text(
                  trialLabel(r),
                  style: TypeScale.small.copyWith(color: p.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (widget.wide) Expanded(flex: 2, child: Text(clockTime(r.createdAt), style: secondary)),
          if (widget.wide)
            Expanded(
              flex: 2,
              child: Text(S.captureName(r.config), style: TypeScale.body.copyWith(color: p.textSecondary)),
            ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerLeft,
              child: VerdictBadge(tone: toneOf(r.verdict), size: VerdictBadgeSize.small),
            ),
          ),
          if (widget.wide)
            Expanded(child: Text(less == null ? S.notAvailable : '${less.score}', style: secondary)),
          if (widget.wide)
            Expanded(
              flex: 2,
              child: Text(r.risk.band == null ? S.notAvailable : bandLabel(r.risk.band!), style: secondary),
            ),
        ],
      ),
    );

    return Semantics(
      button: true,
      label: '${S.trialContext(r.id)}, ${trialLabel(r)}',
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => open())},
        child: GestureDetector(
          onTap: open,
          child: _focused
              ? DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(color: p.focusRing, width: Borders.focusRing),
                  ),
                  child: row,
                )
              : row,
        ),
      ),
    );
  }
}
