import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';

/// Session trials as a table on wide screens, stacked rows on narrow ones.
class SessionTable extends StatelessWidget {
  const SessionTable({super.key, required this.results});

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
            child: Wrap(
              spacing: Space.x2,
              runSpacing: Space.x1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                VerdictBadge(tone: toneOf(r.verdict), size: VerdictBadgeSize.small),
                if (r.checklistDisagrees)
                  const AppChip(
                    label: S.sessionDisagrees,
                    icon: AppIcons.disagree,
                    dense: true,
                    tooltip: S.checklistDisagrees,
                  ),
              ],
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
