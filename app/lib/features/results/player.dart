import 'dart:math' as math;

import 'package:flutter/foundation.dart';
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
  const ResultPlayer({
    super.key,
    required this.result,
    required this.controller,
    this.focusItem,
    this.reviewItem,
    this.reviewControls,
  });

  final LessItem? reviewItem;
  final Widget? reviewControls;

  final ScreeningResult result;
  final PlaybackController controller;

  /// The LESS item in focus in the checklist; its joints are ringed.
  final ValueListenable<LessItem?>? focusItem;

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
    if (widget.reviewItem != old.reviewItem) {
      _view = switch (widget.reviewItem?.plane) {
        LessPlane.sagittal => CameraView.sagittal,
        LessPlane.frontal => CameraView.frontal,
        LessPlane.both || null => _view,
      };
    }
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
            final atFlaggedEvent =
                events != null &&
                (((f - events.icFrame).abs() <= 1 && flaggedAtIc) ||
                    (f == events.kfmaxFrame && flaggedAtPeak));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.reviewControls case final controls?) ...[
                  controls,
                  const SizedBox(height: Space.x2),
                ],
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
                            child: ValueListenableBuilder<LessItem?>(
                              valueListenable: widget.focusItem ?? _noFocus,
                              builder: (context, item, _) {
                                // The item in focus wins; otherwise the knees at a
                                // flagged event. Only a flagged item gets colour (the
                                // risk colour); any other item is ringed in neutral ink,
                                // so flagged and not flagged never read as red / green.
                                final (ring, color) = item != null
                                    ? (
                                        jointsOf(item),
                                        less?.of(item).state == LessItemState.flagged ? p.elevated : p.ink,
                                      )
                                    : atFlaggedEvent
                                    ? (_knees, p.elevated)
                                    : (const <PoseLandmark>{}, null);
                                // The ring fades in each time the focus changes.
                                return TweenAnimationBuilder<double>(
                                  key: ValueKey((item, atFlaggedEvent)),
                                  tween: Tween(begin: 0, end: 1),
                                  duration: context.motion(Motion.fast),
                                  curve: Motion.standard,
                                  builder: (context, t, _) => CustomPaint(
                                    painter: SkeletonPainter(
                                      sequence: sequence,
                                      frame: f,
                                      left: p.textPrimary,
                                      right: p.markNeutral,
                                      floor: p.borderStrong,
                                      lowConfidence: p.textTertiary,
                                      ring: ring,
                                      ringColor: color?.withValues(alpha: t),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        Positioned(
                          left: Space.x3,
                          right: Space.x3,
                          bottom: Space.x3,
                          child: Text(
                            r.provenance.isDemo ? S.playerSyntheticNote : S.playerTrackedNote,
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

const Set<PoseLandmark> _knees = {PoseLandmark.leftKnee, PoseLandmark.rightKnee};
final ValueListenable<LessItem?> _noFocus = ValueNotifier(null);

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
///
/// A jump of more than one frame (a LESS row, IC / KFmax, a tap on a chart)
/// makes the playhead glide to its new place so the eye can follow it; the
/// controller has already seeked once, so nothing in between is drawn.
/// Playback, single-frame steps and dragging move it instantly, so it never
/// trails the pointer or the picture.
class EventTimeline extends StatefulWidget {
  const EventTimeline({super.key, required this.controller, this.events, this.lowConfidence = const []});

  final PlaybackController controller;
  final LandingEvents? events;

  /// Frame ranges (inclusive) where landmarks fell below the confidence gate.
  /// Drawn as labelled bands, so the failure is shown by position and text,
  /// not colour alone.
  final List<(int, int)> lowConfidence;

  static const playheadKey = ValueKey('playhead');

  @override
  State<EventTimeline> createState() => _EventTimelineState();
}

class _EventTimelineState extends State<EventTimeline> {
  late int _prev;
  bool _dragging = false;
  bool _glide = false;

  @override
  void initState() {
    super.initState();
    // Read now, not lazily: a lazy read inside _onFrame would see the new frame.
    _prev = widget.controller.frame;
    widget.controller.addListener(_onFrame);
  }

  @override
  void didUpdateWidget(EventTimeline old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onFrame);
      widget.controller.addListener(_onFrame);
      _prev = widget.controller.frame;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onFrame);
    super.dispose();
  }

  // Runs before the rebuild the same change triggers, so build sees the
  // decision for this move.
  void _onFrame() {
    final c = widget.controller;
    final next = !c.playing && !_dragging && (c.frame - _prev).abs() > 1;
    _prev = c.frame;
    if (next != _glide) setState(() => _glide = next);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.controller;
    final lowConfidence = widget.lowConfidence;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        double x(int frame) => c.length <= 1 ? 0 : frame / (c.length - 1) * w;
        void seekAt(double dx) {
          c
            ..pause()
            ..seek((dx / w * (c.length - 1)).round());
        }

        final e = widget.events;
        final at = c.length <= 1 ? 0.0 : c.frame / (c.length - 1);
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
            onHorizontalDragStart: (_) => _dragging = true,
            onHorizontalDragEnd: (_) => _dragging = false,
            onHorizontalDragCancel: () => _dragging = false,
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
                    // Played part of the track: full width, scaled from the left
                    // (transform only, so a glide never relayouts the stack).
                    Positioned(
                      left: 0,
                      top: 24,
                      child: _Glide(
                        to: at,
                        glide: _glide,
                        builder: (t) => Transform(
                          transform: Matrix4.diagonal3Values(t, 1, 1),
                          child: Container(
                            width: w,
                            height: 4,
                            decoration: BoxDecoration(
                              color: p.markNeutral,
                              borderRadius: BorderRadius.circular(Radii.mark),
                            ),
                          ),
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
                      left: -5,
                      top: 21,
                      child: _Glide(
                        to: at,
                        glide: _glide,
                        builder: (t) => Transform.translate(
                          offset: Offset(t * w, 0),
                          child: Container(
                            key: EventTimeline.playheadKey,
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: p.accentText,
                              borderRadius: BorderRadius.circular(Radii.mark),
                            ),
                          ),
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

/// Animates the playhead's 0..1 position: a [Motion.base] glide when [glide]
/// is set, otherwise straight to [to].
class _Glide extends StatelessWidget {
  const _Glide({required this.to, required this.glide, required this.builder});

  final double to;
  final bool glide;
  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: to),
    duration: glide ? context.motion(Motion.base) : Duration.zero,
    curve: Motion.emphasized,
    builder: (_, t, _) => builder(t),
  );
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
