import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/build_info.dart';
import '../../app/providers.dart';
import '../../app/session.dart';
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/presentation.dart';
import 'runtime_probe.dart';

String _stageTitle(PipelineStage s) => switch (s) {
  PipelineStage.validate => S.stageValidate,
  PipelineStage.pose => S.stagePose,
  PipelineStage.events => S.stageEvents,
  PipelineStage.kinematics => S.stageKinematics,
  PipelineStage.score => S.stageScore,
  PipelineStage.explain => S.stageExplain,
};

/// Engineering view of the running build: which pipeline, how long each
/// stage of the last run took, and what the browser reports (memory, and
/// every request since load, so the privacy claim can be checked live).
class RuntimeDrawer extends ConsumerStatefulWidget {
  const RuntimeDrawer({super.key});

  static const testKey = ValueKey('runtime-drawer');

  @override
  ConsumerState<RuntimeDrawer> createState() => _RuntimeDrawerState();
}

class _RuntimeDrawerState extends ConsumerState<RuntimeDrawer> {
  RuntimeSnapshot _snapshot = readRuntime();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pipeline = ref.watch(pipelineProvider);
    final last = ref.watch(sessionProvider).firstOrNull;
    // Per run (D-027 1): the last run's own provenance says whether it was demo data.
    final demo = last?.provenance.isDemo ?? false;
    final s = _snapshot;
    final mono = TypeScale.mono.tabular.copyWith(color: p.textPrimary);

    Widget kv(String label, Widget value, {String? note}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x1 + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(label, style: TypeScale.small.copyWith(color: p.textSecondary)),
              ),
              const SizedBox(width: Space.x3),
              Flexible(
                child: Align(alignment: Alignment.centerRight, child: value),
              ),
            ],
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(note, style: TypeScale.caption.copyWith(color: p.textTertiary)),
            ),
        ],
      ),
    );
    Widget text(String v) => Text(v, style: mono, textAlign: TextAlign.right);
    Widget section(String title, List<Widget> rows) => Padding(
      padding: const EdgeInsets.only(top: Space.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(title),
          const SizedBox(height: Space.x2),
          Divider(height: 1, color: p.border),
          const SizedBox(height: Space.x1),
          ...rows,
        ],
      ),
    );

    final timings = last?.timings ?? const <StageTiming>[];
    final maxMs = timings.fold(1, (m, t) => t.ms > m ? t.ms : m);
    final poseMs = timings.where((t) => t.stage == PipelineStage.pose).firstOrNull?.ms;
    final fps = last == null || poseMs == null || poseMs == 0
        ? null
        : last.pose.frameCount * [last.pose.frontal, ?last.pose.sagittal].length / (poseMs / 1000);

    return Drawer(
      key: RuntimeDrawer.testKey,
      width: 400,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.x5, Space.x4, Space.x5, Space.x8),
          children: [
            Row(
              children: [
                Icon(AppIcons.runtime, size: 18, color: p.textPrimary),
                const SizedBox(width: Space.x2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(S.runtimeTitle, style: TypeScale.title.copyWith(color: p.textPrimary)),
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.close,
                  tooltip: S.close,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: Space.x1),
            Text(S.runtimeSubtitle, style: TypeScale.small.copyWith(color: p.textSecondary)),
            const SizedBox(height: Space.x2),
            const ShortcutHint(keys: ['Ctrl / ⌘', '.']),
            section(S.runtimePipeline, [
              kv(S.backendLabel, text(pipeline.backendName)),
              kv(S.modelLabel, text(pipeline.modelVersion)),
              if (demo) kv(S.runtimeModelMemory, text(S.runtimeModelNone)),
              kv(S.rulesLabel, text(rulesVersion)),
              kv(S.versionLabel, text(appVersion)),
              kv(S.buildLabel, text(buildLabelFor(ref.watch(buildIdProvider)))),
              kv(
                S.runtimeData,
                demo
                    ? const DemoDataPill()
                    : Text(S.runtimeDataReal, style: TypeScale.small.copyWith(color: p.textPrimary)),
              ),
            ]),
            section(S.runtimeLastRun, [
              if (last == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.x2),
                  child: Text(S.runtimeNoRun, style: TypeScale.small.copyWith(color: p.textSecondary)),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.only(top: Space.x1, bottom: Space.x2),
                  child: Text(
                    '${S.trialContext(last.id)} · ${trialLabel(last)}',
                    style: TypeScale.small.copyWith(color: p.textPrimary),
                  ),
                ),
                kv(
                  S.poseDelegateLabel,
                  text(S.poseDelegateValue(last.provenance)),
                  note: S.poseDelegateRangeNote(last.provenance.delegate.delegate),
                ),
                for (final t in timings) _StageBar(title: _stageTitle(t.stage), ms: t.ms, maxMs: maxMs),
                kv(S.runtimeTotal, text(S.stageMs(last.totalMs))),
                if (fps != null)
                  kv(
                    S.runtimeThroughput,
                    text(S.runtimeFramesPerSecond(fps.toStringAsFixed(0))),
                    note: demo ? S.runtimeSimulated : null,
                  ),
              ],
            ]),
            section(S.runtimeBrowser, [
              if (!s.supported)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.x2),
                  child: Text(S.runtimeUnavailable, style: TypeScale.small.copyWith(color: p.textSecondary)),
                )
              else ...[
                kv(
                  S.runtimeOtherOrigins,
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        s.otherOrigins.isEmpty ? AppIcons.onDevice : AppIcons.systemError,
                        size: 14,
                        color: s.otherOrigins.isEmpty ? p.textSecondary : p.errorFg,
                      ),
                      const SizedBox(width: Space.x1),
                      text('${s.otherOrigins.length}'),
                    ],
                  ),
                  note: s.otherOrigins.isEmpty ? S.runtimeSinceLoad : s.otherOrigins.join(', '),
                ),
                kv(S.runtimeSameOrigin, text('${s.sameOriginRequests}')),
                kv(
                  S.runtimeHeap,
                  text(
                    s.heapUsedBytes == null
                        ? S.runtimeNotReported
                        : S.megabytes((s.heapUsedBytes! / (1024 * 1024)).toStringAsFixed(1)),
                  ),
                  note: demo ? S.runtimeHeapNote : null,
                ),
                kv(S.runtimeThreads, text(s.cpuThreads == null ? S.runtimeNotReported : '${s.cpuThreads}')),
              ],
              const SizedBox(height: Space.x3),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton.ghost(
                  label: S.runtimeRefresh,
                  leadingIcon: AppIcons.retry,
                  size: AppButtonSize.small,
                  onPressed: () => setState(() => _snapshot = readRuntime()),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// One stage's latency as a mono number with a proportional bar.
class _StageBar extends StatelessWidget {
  const _StageBar({required this.title, required this.ms, required this.maxMs});

  final String title;
  final int ms;
  final int maxMs;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: '$title ${S.stageMs(ms)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.x1),
        child: Row(
          children: [
            SizedBox(
              width: 128,
              child: Text(title, style: TypeScale.small.copyWith(color: p.textPrimary)),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: c.maxWidth * (ms / maxMs).clamp(0.0, 1.0),
                    height: 6,
                    color: p.markNeutral,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 72,
              child: Text(
                S.stageMs(ms),
                textAlign: TextAlign.right,
                style: TypeScale.mono.tabular.copyWith(color: p.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
