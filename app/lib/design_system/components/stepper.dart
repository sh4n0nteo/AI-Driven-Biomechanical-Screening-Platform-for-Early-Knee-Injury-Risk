import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../icons.dart';
import '../theme.dart';
import '../tokens.dart';
import 'animated_count.dart';

enum StepStatus { pending, active, done, failed }

@immutable
class StepData {
  const StepData({required this.title, required this.status, this.progress = 0, this.elapsedMs, this.detail});

  final String title;
  final StepStatus status;

  /// 0..1, meaningful while [status] is active.
  final double progress;

  /// Shown once the step completes.
  final int? elapsedMs;
  final String? detail;
}

/// Vertical pipeline stepper. Active steps show determinate progress (a ring
/// and a hairline bar), never an indeterminate spinner: each stage reports
/// real progress.
class AppStepper extends StatelessWidget {
  const AppStepper({super.key, required this.steps});

  final List<StepData> steps;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < steps.length; i++) _StepRow(step: steps[i], isLast: i == steps.length - 1),
    ],
  );
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.isLast});

  final StepData step;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = step;
    final titleColor = switch (s.status) {
      StepStatus.pending => p.textSecondary,
      StepStatus.failed => p.errorFg,
      _ => p.textPrimary,
    };
    final trailing = switch (s.status) {
      StepStatus.done when s.elapsedMs != null => S.stageMs(s.elapsedMs!),
      StepStatus.active => S.stagePercent((s.progress * 100).round()),
      StepStatus.pending => S.stagePending,
      StepStatus.failed => S.stageFailed,
      _ => '',
    };
    final statusWord = switch (s.status) {
      StepStatus.pending => S.stepWaiting,
      StepStatus.active => S.stepInProgress,
      StepStatus.done => S.stepComplete,
      StepStatus.failed => S.stepStopped,
    };

    return Semantics(
      label: '${s.title}, $statusWord${trailing.isEmpty ? '' : ', $trailing'}',
      liveRegion: s.status == StepStatus.active,
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 24,
              child: Column(
                children: [
                  _StepGlyph(status: s.status, progress: s.progress),
                  // The connector draws down from a step to the next as the
                  // step completes (D-033), so the hand-over is seen.
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 1,
                        margin: const EdgeInsets.symmetric(vertical: Space.x1),
                        color: p.border,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: s.status == StepStatus.done ? 1 : 0),
                          duration: context.motion(Motion.base),
                          curve: Motion.standard,
                          builder: (_, t, child) => Transform(
                            alignment: Alignment.topCenter,
                            transform: Matrix4.diagonal3Values(1, t, 1),
                            child: child,
                          ),
                          child: ColoredBox(color: p.textSecondary, child: const SizedBox.expand()),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: Space.x3),
            Expanded(
              child: Padding(
                // The bar slot below is always reserved (8px), so this padding
                // is 8px, not 16: rows keep their height and nothing below a
                // step moves when it starts or finishes.
                padding: EdgeInsets.only(bottom: isLast ? 0 : Space.x2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 24,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.title,
                              style: (s.status == StepStatus.active ? TypeScale.bodyStrong : TypeScale.body)
                                  .copyWith(color: titleColor),
                            ),
                          ),
                          if (s.status == StepStatus.done && s.elapsedMs != null)
                            // A finished stage's time counts up to what it measured.
                            AnimatedCount(
                              value: s.elapsedMs!,
                              from: 0,
                              format: (v) => S.stageMs(v.toInt()),
                              style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
                            )
                          else
                            Text(
                              trailing,
                              style: TypeScale.small.tabular.copyWith(
                                color: s.status == StepStatus.failed ? p.errorFg : p.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.x1 + 2),
                    // Shown while active; on completion it fills to the end,
                    // then fades, so the step visibly finishes before it rests.
                    AnimatedOpacity(
                      opacity: s.status == StepStatus.active ? 1 : 0,
                      duration: context.motion(Motion.base),
                      curve: Motion.standard,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Radii.mark),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: s.status == StepStatus.done ? 1 : s.progress),
                          duration: context.motion(Motion.base),
                          curve: Motion.standard,
                          builder: (_, v, _) => LinearProgressIndicator(
                            value: v,
                            minHeight: 2,
                            backgroundColor: p.border,
                            color: p.accentText,
                          ),
                        ),
                      ),
                    ),
                    if (s.detail != null) ...[
                      const SizedBox(height: Space.x1),
                      Text(s.detail!, style: TypeScale.caption.copyWith(color: p.textSecondary)),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepGlyph extends StatelessWidget {
  const _StepGlyph({required this.status, required this.progress});

  final StepStatus status;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // A status change swaps the glyph with a short fade and scale, so a step
    // ticking over reads as an event rather than a flicker.
    return SizedBox(
      width: 24,
      height: 24,
      child: AnimatedSwitcher(
        duration: context.motion(Motion.fast),
        switchInCurve: Motion.standard,
        switchOutCurve: Motion.exit,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(a), child: child),
        ),
        child: KeyedSubtree(
          key: ValueKey(status),
          child: switch (status) {
            StepStatus.pending => Center(
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: p.borderStrong),
                ),
              ),
            ),
            StepStatus.active => TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: context.motion(Motion.base),
              curve: Motion.standard,
              builder: (_, v, _) => CustomPaint(
                painter: _RingPainter(progress: v, track: p.border, color: p.accentText),
              ),
            ),
            StepStatus.done => Center(
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(shape: BoxShape.circle, color: p.ink),
                child: Icon(AppIcons.check, size: 12, color: p.surface),
              ),
            ),
            StepStatus.failed => Center(
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: p.errorFg),
                ),
                child: Icon(AppIcons.close, size: 12, color: p.errorFg),
              ),
            ),
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.track, required this.color});

  final double progress;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const r = 8.0;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, stroke..color = track);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      stroke..color = color,
    );
    canvas.drawCircle(c, 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}
