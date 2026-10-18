import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import '../shared/playback_controller.dart';
import '../shared/presentation.dart';
import '../shared/skeleton_painter.dart';

/// Skeleton player with an event-marked timeline and keyboard control.
///
/// Keys (while the player has focus): left/right step one frame, I jumps to
/// initial contact, K to peak knee flexion, Space plays or pauses.
class ResultPlayer extends StatefulWidget {
  const ResultPlayer({super.key, required this.result, required this.controller});

  final ScreeningResult result;
  final PlaybackController controller;

  @override
  State<ResultPlayer> createState() => _ResultPlayerState();
}

class _ResultPlayerState extends State<ResultPlayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final FocusNode _focus = FocusNode(debugLabel: 'player');
  Duration _last = Duration.zero;
  CameraView _view = CameraView.frontal;
  bool _focused = false;

  PlaybackController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onPlayback);
  }

  @override
  void didUpdateWidget(ResultPlayer old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onPlayback);
      widget.controller.addListener(_onPlayback);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onPlayback);
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onPlayback() {
    if (_c.playing && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!_c.playing && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final delta = elapsed - _last;
    // Advance in whole frames only; carry the remainder.
    final frames = (delta.inMicroseconds * _c.fps / 1e6).floor();
    if (frames > 0) {
      _last += Duration(microseconds: (frames * 1e6 / _c.fps).round());
      _c.advance(Duration(microseconds: (frames * 1e6 / _c.fps).round()));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final events = widget.result.events;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _c.step(-1);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _c.step(1);
    } else if (key == LogicalKeyboardKey.keyI && events != null) {
      _c
        ..pause()
        ..seek(events.icFrame);
    } else if (key == LogicalKeyboardKey.keyK && events != null) {
      _c
        ..pause()
        ..seek(events.kfmaxFrame);
    } else if (key == LogicalKeyboardKey.space && e is KeyDownEvent) {
      _c.toggle();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = widget.result;
    final events = r.events;
    final less = r.explanation?.less;
    final sequence = _view == CameraView.sagittal && r.pose.sagittal != null
        ? r.pose.sagittal!
        : r.pose.frontal;
    // The run stopped before pose produced any frame (e.g. the video could not be read).
    if (sequence.length == 0) {
      return AppCard(
        title: S.resultsPlayer,
        child: Text(S.playerNoLandmarks, style: TypeScale.body.copyWith(color: p.textSecondary)),
      );
    }

    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      onFocusChange: (v) => setState(() => _focused = v),
      child: AppCard(
        title: S.resultsPlayer,
        trailing: r.pose.sagittal == null
            ? null
            : SegmentedControl<CameraView>(
                options: CameraView.values,
                selected: _view,
                onChanged: (v) => setState(() => _view = v),
                labelOf: (v) => v == CameraView.frontal ? S.playerFront : S.playerSide,
              ),
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) {
            final f = _c.frame;
            final flaggedAtIc = less?.of(LessItem.medialKneePositionIc).state == LessItemState.flagged;
            final flaggedAtPeak =
                less?.of(LessItem.medialKneeDisplacement).state == LessItemState.flagged ||
                (less?.of(LessItem.overallImpression).points ?? 0) == 2;
            final highlight = events == null
                ? null
                : ((f - events.icFrame).abs() <= 1 && flaggedAtIc) ||
                      (f == events.kfmaxFrame && flaggedAtPeak)
                ? p.elevated
                : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  onTap: _focus.requestFocus,
                  child: Container(
                    height: 420,
                    decoration: BoxDecoration(
                      color: p.subtle,
                      borderRadius: BorderRadius.circular(Radii.control),
                      border: Border.all(color: _focused ? p.focusRing : p.border, width: _focused ? 2 : 1),
                    ),
                    child: Stack(
                      children: [
                        // The bottom strip is reserved for the caption so the
                        // floor line and feet never run under it.
                        Positioned(
                          left: 0,
                          top: 0,
                          right: 0,
                          bottom: Space.x8,
                          child: Semantics(
                            label: S.frameCounter(f + 1, _c.length, _c.ms),
                            child: CustomPaint(
                              painter: SkeletonPainter(
                                sequence: sequence,
                                frame: f,
                                left: p.textPrimary,
                                right: p.markNeutral,
                                floor: p.borderStrong,
                                lowConfidence: p.textTertiary,
                                highlight: highlight,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: Space.x3,
                          right: Space.x3,
                          bottom: Space.x3,
                          child: Text(
                            S.playerSyntheticNote,
                            style: TypeScale.monoLabel.copyWith(color: p.textSecondary),
                          ),
                        ),
                        if (r.kinematics != null)
                          Positioned(
                            right: Space.x3,
                            top: Space.x3,
                            child: _Readout(series: r.kinematics!, frame: f),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Space.x3),
                EventTimeline(
                  controller: _c,
                  events: events,
                  lowConfidence: [for (final s in r.quality.spans) (s.startFrame, s.endFrame)],
                ),
                const SizedBox(height: Space.x2),
                Wrap(
                  spacing: Space.x1,
                  runSpacing: Space.x2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppIconButton(icon: AppIcons.stepBack, tooltip: S.stepBack, onPressed: () => _c.step(-1)),
                    AppIconButton(
                      icon: _c.playing ? AppIcons.pause : AppIcons.play,
                      tooltip: _c.playing ? S.pause : S.play,
                      onPressed: _c.toggle,
                    ),
                    AppIconButton(
                      icon: AppIcons.stepForward,
                      tooltip: S.stepForward,
                      onPressed: () => _c.step(1),
                    ),
                    if (events != null) ...[
                      const SizedBox(width: Space.x2),
                      AppButton.ghost(
                        label: S.markerIc,
                        size: AppButtonSize.small,
                        tooltip: S.jumpToIc,
                        onPressed: () => _c
                          ..pause()
                          ..seek(events.icFrame),
                      ),
                      AppButton.ghost(
                        label: S.markerKfmax,
                        size: AppButtonSize.small,
                        tooltip: S.jumpToKfmax,
                        onPressed: () => _c
                          ..pause()
                          ..seek(events.kfmaxFrame),
                      ),
                    ],
                    const SizedBox(width: Space.x3),
                    Text(
                      S.frameCounter(f + 1, _c.length, _c.ms),
                      style: TypeScale.small.tabular.copyWith(color: p.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: Space.x2),
                const ShortcutHint(label: S.playerKeysHint, keys: S.galleryKeysPlayer),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({required this.series, required this.frame});

  final KinematicSeries series;
  final int frame;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = TypeScale.small.tabular.copyWith(color: p.textPrimary);
    final label = TypeScale.monoLabel.copyWith(color: p.textSecondary);
    Widget row(String name, double l, double r, {bool estimated = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 108, child: Text(name.toUpperCase(), style: label)),
          Text('${S.leftShort} ${degrees(l)}   ${S.rightShort} ${degrees(r)}', style: style),
          if (estimated) ...[
            const SizedBox(width: Space.x2),
            const AppChip(label: S.lessEstimated, dense: true),
          ],
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.x3, vertical: Space.x2),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          row(
            S.readoutKnee,
            series.kneeFlexionLeft[frame],
            series.kneeFlexionRight[frame],
            estimated: series.kneeFlexionBasis == MeasurementBasis.estimated,
          ),
          row(S.readoutFppa, series.fppaLeft[frame], series.fppaRight[frame]),
        ],
      ),
    );
  }
}

/// Scrubber with labelled IC and KFmax markers. Tap or drag to seek; it is
/// exposed to assistive technology as a slider.
class EventTimeline extends StatelessWidget {
  const EventTimeline({super.key, required this.controller, this.events, this.lowConfidence = const []});

  final PlaybackController controller;
  final LandingEvents? events;

  /// Frame ranges (inclusive) where landmarks fell below the confidence gate.
  /// Drawn as labelled bands, so the failure is shown by position and text,
  /// not colour alone.
  final List<(int, int)> lowConfidence;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = controller;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        double x(int frame) => c.length <= 1 ? 0 : frame / (c.length - 1) * w;
        void seekAt(double dx) {
          c
            ..pause()
            ..seek((dx / w * (c.length - 1)).round());
        }

        final e = events;
        return Semantics(
          slider: true,
          label: S.landingPhase,
          value: S.frameCounter(c.frame + 1, c.length, c.ms),
          increasedValue: S.frameCounter(
            (c.frame + 2).clamp(1, c.length),
            c.length,
            ((c.frame + 1).clamp(0, c.length - 1) / c.fps * 1000).round(),
          ),
          decreasedValue: S.frameCounter(
            c.frame.clamp(1, c.length),
            c.length,
            ((c.frame - 1).clamp(0, c.length - 1) / c.fps * 1000).round(),
          ),
          onIncrease: () => c.step(1),
          onDecrease: () => c.step(-1),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => seekAt(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => seekAt(d.localPosition.dx.clamp(0, w)),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: SizedBox(
                height: 40,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 24,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.border,
                          borderRadius: BorderRadius.circular(Radii.mark),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 24,
                      child: Container(
                        width: x(c.frame),
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.markNeutral,
                          borderRadius: BorderRadius.circular(Radii.mark),
                        ),
                      ),
                    ),
                    for (final (i, (start, end)) in lowConfidence.indexed) ...[
                      Positioned(
                        left: x(start),
                        width: math.max(2, x(end) - x(start)),
                        top: 20,
                        height: 12,
                        child: CustomPaint(painter: _HatchPainter(color: p.textPrimary)),
                      ),
                      if (i == 0)
                        Positioned(
                          left: x(start),
                          top: 0,
                          child: Text(
                            S.timelineLowConfidence.toUpperCase(),
                            style: TypeScale.monoLabel.copyWith(color: p.textPrimary),
                          ),
                        ),
                    ],
                    if (e != null)
                      for (final (frame, label) in [
                        (e.icFrame, S.markerIc),
                        (e.kfmaxFrame, S.markerKfmax),
                      ]) ...[
                        Positioned(
                          left: x(frame) - 0.5,
                          top: 16,
                          child: Container(width: 1, height: 20, color: p.textSecondary),
                        ),
                        Positioned(
                          left: x(frame) + 4,
                          top: 0,
                          child: Text(
                            label.toUpperCase(),
                            style: TypeScale.monoLabel.copyWith(color: p.textSecondary),
                          ),
                        ),
                      ],
                    Positioned(
                      left: x(c.frame) - 5,
                      top: 21,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: p.accentText,
                          borderRadius: BorderRadius.circular(Radii.mark),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Diagonal hatching with a solid outline: reads as "missing data" without
/// relying on colour.
class _HatchPainter extends CustomPainter {
  const _HatchPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var x = -size.height; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), line);
    }
    canvas.restore();
    canvas.drawRect(
      (Offset.zero & size).deflate(0.5),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_HatchPainter old) => old.color != color;
}
