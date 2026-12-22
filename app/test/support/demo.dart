import 'dart:io';

import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/pipeline/real_pipeline.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

export 'package:acl_screening/pipeline/real_pipeline.dart' show DemoTrial;

/// The demo trials' files, read from disk once per test isolate (D-039).
final testDemos = DemoLibrary((path) async => File(path).readAsStringSync());

/// The app's one pipeline with the demo replay, unpaced unless [delay] is given.
RealScreeningPipeline demoPipeline({
  DelegateChoice delegate = const DelegateChoice(PoseDelegate.cpu),
  Future<void> Function(Duration)? delay,
  DateTime Function()? clock,
}) => RealScreeningPipeline(
  assets: RealPipelineAssets.current,
  delegate: delegate,
  demoPose: demoPoseRunner(testDemos, delay: delay ?? (_) async {}),
  clock: clock,
);

/// Runs a demo trial to its end.
Future<List<PipelineEvent>> runDemo(
  DemoTrial t, {
  DelegateChoice delegate = const DelegateChoice(PoseDelegate.cpu),
}) => demoPipeline(delegate: delegate).run(VideoInput.demo(t.id), t.config).toList();

/// A demo trial's result (completed, or the unassessable result of a failed run).
Future<ScreeningResult> demoResult(
  DemoTrial t, {
  DelegateChoice delegate = const DelegateChoice(PoseDelegate.cpu),
}) async => switch ((await runDemo(t, delegate: delegate)).last) {
  PipelineCompleted(:final result) => result,
  PipelineFailed(:final result?) => result,
  final e => throw StateError('no result: $e'),
};

/// Provider overrides for widget tests: [pipeline] (default: [demoPipeline])
/// and the demo files from disk.
List<Override> demoOverrides([ScreeningPipeline? pipeline]) => [
  pipelineProvider.overrideWithValue(pipeline ?? demoPipeline()),
  demoLibraryProvider.overrideWithValue(testDemos),
];
