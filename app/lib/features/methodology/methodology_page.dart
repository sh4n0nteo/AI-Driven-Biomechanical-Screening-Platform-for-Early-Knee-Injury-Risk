import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/shell.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';

/// How the screen works, the checklist rules with their provenance, and its
/// limits. Thresholds and versions are read from the config and the active
/// pipeline, so this page cannot drift from what the code runs.
class MethodologyPage extends ConsumerWidget {
  const MethodologyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final pipeline = ref.watch(pipelineProvider);
    final wide = MediaQuery.sizeOf(context).width >= Layout.compact;

    // Section n enters in slot n + 1, after the title and subtitle; from
    // section 5 on they enter with the sixth block (the six-step cap).
    Widget section(int index, String title, Widget body) => RevealIn.slot(
      index + 1,
      child: Padding(
        padding: const EdgeInsets.only(top: Space.x12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeading(title, index: index),
            const SizedBox(height: Space.x4),
            body,
          ],
        ),
      ),
    );

    final does = AppCard(
      title: S.methodDoesLabel,
      child: _Bullets(S.methodDoes, icon: AppIcons.check),
    );
    final doesNot = AppCard(
      title: S.methodDoesNotLabel,
      child: _Bullets(S.methodDoesNot, icon: AppIcons.close),
    );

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
              child: Text(S.methodologyTitle, style: TypeScale.h1.copyWith(color: p.textPrimary)),
            ),
            const SizedBox(height: Space.x1),
            RevealIn.slot(
              1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Text(S.methodologySubtitle, style: TypeScale.body.copyWith(color: p.textSecondary)),
              ),
            ),
            section(
              1,
              S.methodScopeTitle,
              wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: does),
                        const SizedBox(width: Space.x4),
                        Expanded(child: doesNot),
                      ],
                    )
                  : Column(
                      children: [
                        does,
                        const SizedBox(height: Space.x4),
                        doesNot,
                      ],
                    ),
            ),
            section(2, S.methodPipelineTitle, const _Pipeline()),
            section(
              3,
              S.methodPerformanceTitle(ModelEval.current),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      S.methodPerformanceIntro(ModelEval.current),
                      style: TypeScale.body.copyWith(color: p.textSecondary),
                    ),
                    const SizedBox(height: Space.x3),
                    _PerformanceTable(eval: ModelEval.current, wide: wide),
                    const _Divider(),
                    _Statement(label: S.methodRangeLabel, lines: [S.methodRange(ModelEval.current)]),
                    const _Divider(),
                    _Statement(
                      label: S.methodModelLimitsLabel,
                      lines: S.methodModelLimits(ModelEval.current),
                    ),
                    const _Divider(),
                    _Statement(
                      label: S.methodChecklistLabel,
                      lines: [S.lessCutoffCitation, S.methodBaseline, S.methodReferenceLabels],
                    ),
                    const _Divider(),
                    _Statement(
                      label: S.methodSensitivityLabel,
                      lines: [S.methodSensitivity(lessSensitivityThresholds)],
                    ),
                  ],
                ),
              ),
            ),
            section(4, S.methodRulesTitle, const _RulesTable()),
            section(
              5,
              S.methodLimitationsTitle,
              AppCard(
                child: _Bullets([
                  ...S.methodLimitations,
                  S.methodOverlapNote(LessRules.current.overallImpression),
                  S.methodMedialRedundancyNote,
                ]),
              ),
            ),
            section(
              6,
              S.methodDataTitle,
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _KeyValue(S.methodDataReference, S.methodDataReferenceValue),
                    const _KeyValue(S.methodDataPrevalence, S.methodDataPrevalenceValue),
                    _KeyValue(
                      S.methodDataEvaluation,
                      S.methodDataEvaluationValue(ModelEval.current.version, ModelEval.current.sourceCommit),
                      mono: true,
                    ),
                    const _KeyValue(S.methodDataDemo, S.methodDataDemoValue),
                    const _Divider(),
                    const _KeyValue(S.versionLabel, appVersion, mono: true),
                    _KeyValue(S.modelLabel, pipeline.modelVersion, mono: true),
                    _KeyValue(S.rulesLabel, rulesVersion, mono: true),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.x8),
            const RevealIn.slot(8, child: Disclaimer()),
          ],
        ),
      ),
    );
  }
}

/// The shipped model against the baselines (D-017 ladder rows), from model_v1_eval.json.
class _PerformanceTable extends StatelessWidget {
  const _PerformanceTable({required this.eval, required this.wide});

  final ModelEval eval;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget row(Widget name, Widget error, Widget meaning) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x2),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: name),
                Expanded(flex: 2, child: error),
                Expanded(flex: 6, child: meaning),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: name),
                    error,
                  ],
                ),
                const SizedBox(height: Space.x1),
                meaning,
              ],
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          row(
            const SectionLabel(S.methodColModel),
            const SectionLabel(S.methodColError),
            const SectionLabel(S.methodColMeaning),
          ),
        for (final m in LadderModel.values)
          row(
            Text(S.methodModelName(m, eval), style: TypeScale.bodyStrong.copyWith(color: p.textPrimary)),
            Text(
              S.methodError(eval.models[m]!.maeMean, eval.models[m]!.maeSd),
              style: TypeScale.mono.tabular.copyWith(color: p.textPrimary),
            ),
            Text(S.methodModelSentence(m, eval), style: TypeScale.small.copyWith(color: p.textSecondary)),
          ),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.x4),
    child: Divider(height: 1, color: context.palette.border),
  );
}

class _Bullets extends StatelessWidget {
  const _Bullets(this.items, {this.icon});

  final List<String> items;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Space.x3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: Space.x6,
                  child: icon != null
                      ? Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(icon, size: 16, color: p.textSecondary),
                        )
                      : Text(
                          (i + 1).toString().padLeft(2, '0'),
                          style: TypeScale.monoLabel.copyWith(color: p.textTertiary, height: 20 / 11),
                        ),
                ),
                Expanded(
                  child: Text(item, style: TypeScale.body.copyWith(color: p.textPrimary)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Statement extends StatelessWidget {
  const _Statement({required this.label, required this.lines});

  final String label;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(label),
        const SizedBox(height: Space.x2),
        for (final (i, line) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Space.x1),
            child: Text(
              line,
              style: (i == 0 ? TypeScale.bodyStrong : TypeScale.body).copyWith(
                color: i == 0 ? p.textPrimary : p.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue(this.label, this.value, {this.mono = false});

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x1 + 2),
      child: Wrap(
        spacing: Space.x4,
        runSpacing: Space.x1,
        children: [
          SizedBox(
            width: 160,
            child: Text(label, style: TypeScale.small.copyWith(color: p.textSecondary)),
          ),
          Text(value, style: (mono ? TypeScale.mono : TypeScale.body).copyWith(color: p.textPrimary)),
        ],
      ),
    );
  }
}

class _Pipeline extends StatelessWidget {
  const _Pipeline();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, c) {
        // Three columns on wide screens, two on tablets, one on phones.
        final columns = c.maxWidth >= 900
            ? 3
            : c.maxWidth >= 520
            ? 2
            : 1;
        final cell = (c.maxWidth - Space.x4 * (columns - 1)) / columns;
        return Wrap(
          spacing: Space.x4,
          runSpacing: Space.x4,
          children: [
            for (final (i, (title, note)) in S.methodPipelineSteps.indexed)
              ConstrainedBox(
                // Cells in a row share a height so the grid reads as one.
                constraints: BoxConstraints.tightFor(width: cell).copyWith(minHeight: columns > 1 ? 132 : 0),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('M${i + 1}', style: TypeScale.monoLabel.copyWith(color: p.accentText)),
                      const SizedBox(height: Space.x2),
                      Text(title, style: TypeScale.bodyStrong.copyWith(color: p.textPrimary)),
                      const SizedBox(height: Space.x1),
                      Text(note, style: TypeScale.small.copyWith(color: p.textSecondary)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

String _sourceText(LessItem item) => S.basisNote(item.basis);

class _RulesTable extends StatelessWidget {
  const _RulesTable();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.methodRulesIntro, style: TypeScale.body.copyWith(color: p.textSecondary)),
        const SizedBox(height: Space.x4),
        // Legend: what each tag means.
        Wrap(
          spacing: Space.x6,
          runSpacing: Space.x3,
          children: [
            // Only the tags the installed rule set uses.
            for (final s in LessItemSource.values.where((s) => LessItem.values.any((i) => i.source == s)))
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppChip(label: S.tagLabel(s), dense: true),
                    const SizedBox(width: Space.x2),
                    Flexible(
                      child: Text(S.tagNote(s), style: TypeScale.small.copyWith(color: p.textSecondary)),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.x4),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.x5, vertical: Space.x3),
          child: LayoutBuilder(
            builder: (context, c) {
              final tabular = c.maxWidth >= 760;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (tabular)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.x2),
                      child: _RuleRowLayout(
                        number: const SizedBox.shrink(),
                        item: const SectionLabel(S.methodColItem),
                        rule: const SectionLabel(S.methodColRule),
                        tag: const SizedBox.shrink(),
                        source: const SectionLabel(S.methodColSource),
                      ),
                    ),
                  for (final group in LessGroup.values) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: Space.x4, bottom: Space.x1),
                      child: Text(
                        S.lessGroup(group),
                        style: TypeScale.smallStrong.copyWith(color: p.textSecondary),
                      ),
                    ),
                    for (final item in LessItem.values.where((i) => i.group == group))
                      _RuleRow(item: item, tabular: tabular),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: Space.x4),
        _Bullets([S.methodMedialKneeNote, S.methodNormaliserNote(LessRules.current.lengthNormaliser)]),
      ],
    );
  }
}

class _RuleRowLayout extends StatelessWidget {
  const _RuleRowLayout({
    required this.number,
    required this.item,
    required this.rule,
    required this.tag,
    required this.source,
  });

  final Widget number;
  final Widget item;
  final Widget rule;
  final Widget tag;
  final Widget source;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(width: 32, child: number),
      Expanded(flex: 4, child: item),
      const SizedBox(width: Space.x4),
      Expanded(flex: 6, child: rule),
      const SizedBox(width: Space.x4),
      SizedBox(
        width: 116,
        child: Align(alignment: Alignment.topLeft, child: tag),
      ),
      SizedBox(width: 150, child: source),
    ],
  );
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.item, required this.tabular});

  final LessItem item;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final number = Text(
      item.number.toString().padLeft(2, '0'),
      style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
    );
    final name = Text(S.lessItems[item.number - 1], style: TypeScale.body.copyWith(color: p.textPrimary));
    final rule = Text(S.lessRule(item), style: TypeScale.small.copyWith(color: p.textPrimary));
    final tag = AppChip(label: S.tagLabel(item.source), dense: true, tooltip: S.tagNote(item.source));
    final source = Text(_sourceText(item), style: TypeScale.small.copyWith(color: p.textSecondary));

    final row = tabular
        ? _RuleRowLayout(number: number, item: name, rule: rule, tag: tag, source: source)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 32, child: number),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    name,
                    const SizedBox(height: Space.x1),
                    rule,
                    const SizedBox(height: Space.x2),
                    Wrap(
                      spacing: Space.x2,
                      runSpacing: Space.x1,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [tag, source],
                    ),
                  ],
                ),
              ),
            ],
          );

    return Semantics(
      container: true,
      label:
          '${S.lessItemSemantics(item.number, S.lessItems[item.number - 1], S.lessRule(item))}, '
          '${S.tagLabel(item.source)}, ${_sourceText(item)}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Space.x3),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.border)),
        ),
        child: row,
      ),
    );
  }
}
