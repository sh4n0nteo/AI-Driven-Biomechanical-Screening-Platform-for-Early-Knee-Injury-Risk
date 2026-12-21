import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/shell.dart';
import '../../pipeline/real_pipeline.dart' show DemoTrial;
import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../run/run_controller.dart';
import 'capture_setup.dart';
import 'clip_source.dart';
import 'placement_diagram.dart';

class NewScreeningPage extends ConsumerStatefulWidget {
  const NewScreeningPage({super.key});

  @override
  ConsumerState<NewScreeningPage> createState() => _NewScreeningPageState();
}

class _NewScreeningPageState extends ConsumerState<NewScreeningPage> {
  late final ClipSource _source = createClipSource();
  final List<StreamSubscription<Object>> _subs = [];
  bool _dragging = false;
  bool _webcamTab = false;

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_source.drops.listen((clip) => ref.read(captureSetupProvider.notifier).drop(clip)))
      ..add(_source.dragActive.listen((v) => setState(() => _dragging = v)));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _source.dispose();
    super.dispose();
  }

  void _start(VideoInput input, CaptureConfig config) {
    ref.read(runControllerProvider.notifier).start(input, config);
    context.go(Routes.processing);
  }

  Future<void> _pick(CameraView view) async {
    final clip = await _source.pick();
    if (clip != null) ref.read(captureSetupProvider.notifier).setClip(view, clip);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final setup = ref.watch(captureSetupProvider);
    final width = MediaQuery.sizeOf(context).width;

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(S.newStepCapture, index: 1),
        const SizedBox(height: Space.x3),
        LayoutBuilder(
          builder: (context, c) {
            final cards = [
              for (final config in CaptureConfig.values)
                _ConfigCard(
                  config: config,
                  sideCamera: setup.sideCamera,
                  selected: setup.config == config,
                  onTap: () => ref.read(captureSetupProvider.notifier).setConfig(config),
                ),
            ];
            if (c.maxWidth < 560) {
              return Column(
                children: [
                  cards[0],
                  const SizedBox(height: Space.x3),
                  cards[1],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: Space.x3),
                Expanded(child: cards[1]),
              ],
            );
          },
        ),
        if (setup.config == CaptureConfig.twoView) ...[
          const SizedBox(height: Space.x4),
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(S.sideCameraQuestion, style: TypeScale.body.copyWith(color: p.textPrimary)),
              SegmentedControl<ParticipantSide?>(
                options: ParticipantSide.values,
                selected: setup.sideCamera,
                onChanged: (v) => ref.read(captureSetupProvider.notifier).setSideCamera(v!),
                labelOf: (v) => S.participantSide(v!),
              ),
            ],
          ),
        ],
        const SizedBox(height: Space.x10),
        Row(
          children: [
            const Expanded(child: SectionHeading(S.newStepVideo, index: 2)),
            SegmentedControl<bool>(
              options: const [false, true],
              selected: _webcamTab,
              onChanged: (v) => setState(() => _webcamTab = v),
              labelOf: (v) => v ? S.tabWebcam : S.tabUpload,
              iconOf: (v) => v ? AppIcons.camera : AppIcons.upload,
            ),
          ],
        ),
        const SizedBox(height: Space.x3),
        // Webcam recording is off: the browser records WebM or a fragmented,
        // variable-frame-rate MP4, which the pose decoder refuses (D-027 2).
        if (_webcamTab)
          Callout(
            title: S.webcamOffTitle,
            body: S.webcamOffBody,
            icon: AppIcons.camera,
            actions: [
              AppButton(
                label: S.webcamUploadInstead,
                leadingIcon: AppIcons.upload,
                size: AppButtonSize.small,
                onPressed: () => setState(() => _webcamTab = false),
              ),
            ],
          )
        else ...[
          for (final view in setup.requiredViews) ...[
            _ClipSlot(
              view: view,
              clip: setup.clipFor(view),
              issues: setup.issuesFor(view),
              highlighted: _dragging,
              onPick: () => _pick(view),
              onRemove: () => ref.read(captureSetupProvider.notifier).setClip(view, null),
            ),
            const SizedBox(height: Space.x3),
          ],
          // Input-level issues (D-023); the empty side slot already says it is missing.
          for (final issue in setup.inputIssues)
            if (issue.code != ValidationCode.missingSideView) ...[
              _IssueLine(issue),
              const SizedBox(height: Space.x3),
            ],
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton.primary(
              label: S.runScreening,
              leadingIcon: AppIcons.play,
              onPressed: setup.ready ? () => _start(setup.input, setup.config) : null,
            ),
          ),
        ],
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(S.newStepChecklist, index: 3),
        const SizedBox(height: Space.x3),
        const AppCard(child: _Preflight()),
        const SizedBox(height: Space.x10),
        const SectionHeading(S.newStepDemo, index: 4),
        const SizedBox(height: Space.x3),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(S.demoTrialsBody, style: TypeScale.small.copyWith(color: p.textSecondary)),
              const SizedBox(height: Space.x4),
              for (final (trial, label) in [
                (DemoTrial.a, S.demoTrialA),
                (DemoTrial.b, S.demoTrialB),
                (DemoTrial.c, S.demoTrialC),
                (DemoTrial.d, S.demoTrialD),
                (DemoTrial.e, S.demoTrialE),
              ]) ...[
                AppButton(
                  label: label,
                  leadingIcon: AppIcons.film,
                  expand: true,
                  onPressed: () => _start(VideoInput.demo(trial.id), trial.config),
                ),
                const SizedBox(height: Space.x2),
              ],
            ],
          ),
        ),
      ],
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
              child: Text(S.newTitle, style: TypeScale.h1.copyWith(color: p.textPrimary)),
            ),
            const SizedBox(height: Space.x1),
            RevealIn.slot(
              1,
              child: Text(S.newSubtitle, style: TypeScale.body.copyWith(color: p.textSecondary)),
            ),
            const SizedBox(height: Space.x8),
            // The entrance only moves and fades these; every control in them is
            // live from the first frame (tested: a Two-view tap mid-entrance).
            if (width >= Layout.expanded)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: RevealIn.slot(2, child: main)),
                  const SizedBox(width: Space.x8),
                  Expanded(child: RevealIn.slot(3, child: side)),
                ],
              )
            else ...[
              RevealIn.slot(2, child: main),
              const SizedBox(height: Space.x10),
              RevealIn.slot(3, child: side),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConfigCard extends StatefulWidget {
  const _ConfigCard({
    required this.config,
    required this.sideCamera,
    required this.selected,
    required this.onTap,
  });

  final CaptureConfig config;
  final ParticipantSide? sideCamera;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ConfigCard> createState() => _ConfigCardState();
}

class _ConfigCardState extends State<_ConfigCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final twoView = widget.config == CaptureConfig.twoView;
    final borderColor = _focused
        ? p.focusRing
        : widget.selected
        ? p.accentText
        : (_hovered ? p.borderStrong : p.border);
    final card = AnimatedContainer(
      duration: context.motion(Motion.fast),
      padding: const EdgeInsets.all(Space.x4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: borderColor, width: widget.selected || _focused ? Borders.focusRing : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  twoView ? S.captureTwoViewLong : S.captureSingleView,
                  style: TypeScale.title.copyWith(color: p.textPrimary),
                ),
              ),
              Icon(
                widget.selected ? AppIcons.typical : AppIcons.insufficient,
                size: 18,
                color: widget.selected ? p.accentText : p.textTertiary,
              ),
            ],
          ),
          const SizedBox(height: Space.x3),
          PlacementDiagram(config: widget.config, sideCamera: widget.sideCamera),
          const SizedBox(height: Space.x3),
          Text(
            twoView ? S.twoViewTradeoff : S.singleViewTradeoff,
            style: TypeScale.small.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      selected: widget.selected,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
        child: GestureDetector(onTap: widget.onTap, child: card),
      ),
    );
  }
}

class _ClipSlot extends StatelessWidget {
  const _ClipSlot({
    required this.view,
    required this.clip,
    required this.issues,
    required this.highlighted,
    required this.onPick,
    required this.onRemove,
  });

  final CameraView view;
  final PickedClip? clip;
  final List<ValidationIssue> issues;
  final bool highlighted;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final title = view == CameraView.frontal ? S.slotFrontal : S.slotSagittal;
    final c = clip;

    if (c == null) {
      // Drag-over state animates in (fill, border, a small lift of the icon)
      // so the zone visibly answers the file being dragged across the window.
      final zone = AnimatedContainer(
        duration: context.motion(Motion.fast),
        curve: Motion.standard,
        padding: const EdgeInsets.symmetric(horizontal: Space.x5, vertical: Space.x6),
        decoration: BoxDecoration(
          color: highlighted ? p.subtle : p.surface,
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Wrap(
          spacing: Space.x4,
          runSpacing: Space.x3,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSlide(
                  offset: highlighted ? const Offset(0, -0.2) : Offset.zero,
                  duration: context.motion(Motion.fast),
                  curve: Motion.standard,
                  child: Icon(AppIcons.upload, size: 20, color: highlighted ? p.accentText : p.textSecondary),
                ),
                const SizedBox(width: Space.x3),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SectionLabel(title),
                      const SizedBox(height: 2),
                      Text(S.dropHint, style: TypeScale.body.copyWith(color: p.textPrimary)),
                      Text(S.dropFormats, style: TypeScale.small.copyWith(color: p.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            AppButton(label: S.chooseFile, onPressed: onPick),
          ],
        ),
      );
      return _Swap(
        child: TweenAnimationBuilder<double>(
          key: const ValueKey('empty'),
          tween: Tween(end: highlighted ? 1 : 0),
          duration: context.motion(Motion.fast),
          curve: Motion.standard,
          builder: (context, t, zone) => CustomPaint(
            foregroundPainter: DashedBorderPainter(
              color: Color.lerp(p.markNeutral, p.accentText, t)!,
              radius: Radii.card,
              dash: 5,
              gap: 4,
              strokeWidth: 1 + t,
            ),
            child: zone,
          ),
          child: zone,
        ),
      );
    }

    final size = (c.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    final duration = c.durationSeconds == null
        ? S.readingMetadata
        : S.secondsShort(c.durationSeconds!.toStringAsFixed(1));
    return _Swap(
      child: AppCard(
        key: ValueKey(c),
        padding: const EdgeInsets.all(Space.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // Fixed box: the card is the same height with or without a frame.
                SizedBox(
                  width: 64,
                  height: 40,
                  child: c.firstFrame == null
                      ? Center(child: Icon(AppIcons.film, size: 20, color: p.textSecondary))
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.control),
                          child: Image.memory(c.firstFrame!, fit: BoxFit.cover, excludeFromSemantics: true),
                        ),
                ),
                const SizedBox(width: Space.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionLabel(title),
                      const SizedBox(height: 2),
                      Text(
                        c.name,
                        style: TypeScale.bodyStrong.copyWith(color: p.textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        S.clipSummary(duration, S.megabytes(size)) +
                            (c.width == null ? '' : ' · ${c.width} × ${c.height}'),
                        style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                AppButton.ghost(label: S.replaceFile, size: AppButtonSize.small, onPressed: onPick),
                AppIconButton(
                  icon: AppIcons.trash,
                  tooltip: S.removeFile,
                  onPressed: onRemove,
                  size: AppButtonSize.small,
                ),
              ],
            ),
            for (final issue in issues) ...[
              const SizedBox(height: Space.x2),
              Appear(key: ValueKey(issue.code), child: _IssueLine(issue)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Cross-fades a slot between "drop a file" and the picked clip.
class _Swap extends StatelessWidget {
  const _Swap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(Motion.fast),
    switchInCurve: Motion.standard,
    switchOutCurve: Motion.exit,
    // Passthrough keeps the slot full width (the default Stack loosens the
    // constraints and the drop zone would shrink to its content).
    layoutBuilder: (current, previous) =>
        Stack(alignment: Alignment.topCenter, fit: StackFit.passthrough, children: [...previous, ?current]),
    child: child,
  );
}

class _Preflight extends StatelessWidget {
  const _Preflight();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const items = [
      (AppIcons.person, S.preflightFullBody),
      (AppIcons.camera, S.preflightCameraHeight),
      (AppIcons.timer, S.preflightFrameRate),
      (AppIcons.eye, S.preflightClothing),
    ];
    return Column(
      children: [
        for (final (icon, text) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.x2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: p.textSecondary),
                const SizedBox(width: Space.x3),
                Expanded(
                  child: Text(text, style: TypeScale.body.copyWith(color: p.textPrimary)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _IssueLine extends StatelessWidget {
  const _IssueLine(this.issue);

  final ValidationIssue issue;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = issue.severity == ValidationSeverity.error ? p.errorFg : p.textSecondary;
    return Row(
      children: [
        Icon(
          issue.severity == ValidationSeverity.error ? AppIcons.systemError : AppIcons.info,
          size: 15,
          color: color,
        ),
        const SizedBox(width: Space.x2),
        Expanded(
          child: Text(S.validationMessage(issue.code), style: TypeScale.small.copyWith(color: color)),
        ),
      ],
    );
  }
}
