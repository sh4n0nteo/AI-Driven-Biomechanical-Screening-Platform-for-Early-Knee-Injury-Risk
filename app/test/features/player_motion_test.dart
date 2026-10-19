import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/results/less_card.dart';
import 'package:acl_screening/features/results/player.dart';
import 'package:acl_screening/features/shared/playback_controller.dart';
import 'package:acl_screening/features/shared/presentation.dart';
import 'package:acl_screening/features/shared/skeleton_painter.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Player motion (D-030): a jump seeks once and the playhead glides; steps
/// and playback move it instantly; a LESS item in focus rings its joints.
void main() {
  late ScreeningResult r;
  late PlaybackController c;
  late ValueNotifier<LessItem?> focus;

  Future<void> pump(WidgetTester tester) async {
    r = (await tester.runAsync(
      () => MockScreeningPipeline(
        speed: 0,
        delay: (_) async {},
      ).run(VideoInput.demo(DemoTrial.a.id), DemoTrial.a.config).toList(),
    ))!.whereType<PipelineCompleted>().single.result;
    c = PlaybackController(length: r.pose.frameCount, fps: r.pose.fps, initialFrame: 10);
    focus = ValueNotifier(null);
    addTearDown(c.dispose);
    addTearDown(focus.dispose);
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                ResultPlayer(result: r, controller: c, focusItem: focus),
                LessCard(less: r.explanation!.less, bias: 0, controller: c, focus: focus),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double playheadX(WidgetTester tester) => tester.getRect(find.byKey(EventTimeline.playheadKey)).left;

  testWidgets('a jump seeks once and the playhead glides there', (tester) async {
    await pump(tester);
    final from = playheadX(tester);
    var notified = 0;
    c.addListener(() => notified++);

    c.seek(r.events!.kfmaxFrame);
    await tester.pump();
    expect(notified, 1, reason: 'one seek, no scrub through the frames in between');
    await tester.pump(const Duration(milliseconds: 16));
    final mid = playheadX(tester);
    await tester.pump(Motion.base);
    final to = playheadX(tester);
    expect(to, greaterThan(from));
    expect(mid, greaterThan(from));
    expect(mid, lessThan(to), reason: 'mid-glide on the next frame');
  });

  testWidgets('a single-frame step moves the playhead at once', (tester) async {
    await pump(tester);
    final from = playheadX(tester);
    c.step(1);
    await tester.pump();
    final after = playheadX(tester);
    await tester.pump(Motion.base);
    expect(after, greaterThan(from));
    expect(playheadX(tester), after, reason: 'no trailing animation after a step');
  });

  testWidgets('selecting a LESS row rings that item\'s joints', (tester) async {
    await pump(tester);
    SkeletonPainter painter() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<SkeletonPainter>()
        .single;

    // One flagged and one not-flagged item: only the flagged one gets colour.
    final less = r.explanation!.less.items.where((i) => i.frame != null);
    for (final row in [
      less.firstWhere((i) => i.state == LessItemState.flagged),
      less.firstWhere((i) => i.state == LessItemState.notFlagged),
    ]) {
      final item = row.item;
      await tester.ensureVisible(find.text(S.lessItems[item.number - 1]));
      await tester.tap(find.text(S.lessItems[item.number - 1]));
      await tester.pump(); // the ring's fade-in starts on this frame
      await tester.pump(Motion.fast);
      expect(focus.value, item);
      expect(painter().ring, jointsOf(item));
      final want = row.state == LessItemState.flagged ? AppPalette.light.elevated : AppPalette.light.ink;
      expect(painter().ringColor, want, reason: '${row.state}: no accent green beside the risk colour');
    }
  });
}
