import 'dart:async';
import 'dart:convert';

import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/run/e2e_payload.dart';
import 'package:acl_screening/pipeline/pose/pose_run.dart' hide landmarkCount;
import 'package:acl_screening/pipeline/real_pipeline.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_io.dart';
import 'real_pipeline_test.dart' show inputOf, replay, resultOf;

/// D-032: two-view pose runs both clips at once. The result must be byte for byte what
/// one-clip-at-a-time processing gives: the same pipeline, its pose runner either forced
/// to one clip at a time or left concurrent (the lateral clip finishing first), compared
/// as the JSON the browser harness reads (timings aside).

/// Each call waits until the previous one has returned. Records how many are in flight.
PoseRunner oneAtATime(PoseRunner inner, List<int> inFlight) {
  var last = Future<void>.value();
  var n = 0;
  return (clip, choice, onProgress) {
    final previous = last;
    final finished = Completer<void>();
    last = finished.future;
    return previous.then((_) async {
      inFlight.add(++n);
      try {
        return await inner(clip, choice, onProgress);
      } finally {
        n--;
        finished.complete();
      }
    });
  };
}

/// Calls overlap; the frontal clip is held back so the lateral one finishes first.
PoseRunner concurrent(PoseRunner inner, List<int> inFlight) {
  var n = 0;
  return (clip, choice, onProgress) async {
    inFlight.add(++n);
    await Future<void>.delayed(Duration(milliseconds: clip == 'frontal' ? 20 : 1));
    try {
      return await inner(clip, choice, onProgress);
    } finally {
      n--;
    }
  };
}

/// Fails the named clips, replays the others.
PoseRunner failing(Map<String, Object?> input, Map<String, PoseFailureReason> fail) =>
    (clip, choice, onProgress) async {
      final reason = fail[clip];
      if (reason != null) throw PoseFailure(reason, 'injected $clip');
      return replay(input)(clip, choice, onProgress);
    };

Future<(List<PipelineEvent>, String)> run(
  Map<String, Object?> input,
  PoseRunner pose, {
  bool twoView = true,
  bool sequentialPose = false,
}) async {
  final events =
      await RealScreeningPipeline(
            assets: RealPipelineAssets.current,
            delegate: const DelegateChoice(PoseDelegate.cpu),
            pose: pose,
            clock: () => DateTime.utc(2026, 10, 20),
            sequentialPose: sequentialPose,
          )
          .run(
            inputOf(input, twoView: twoView),
            twoView ? CaptureConfig.twoView : CaptureConfig.singleViewFrontal,
          )
          .toList();
  final last = events.last;
  final payload = switch (last) {
    PipelineFailed(result: null, :final error, :final stage) => {'failed': stage.name, 'error': '$error'},
    _ => e2eResultPayload(resultOf(events))..remove('stageMs'),
  };
  return (events, jsonEncode(payload));
}

void main() {
  final names = (readAny('$goldenDir/cases.json')! as List<Object?>).cast<String>();
  Map<String, Object?> inputOfCase(String name) =>
      readJson('$goldenDir/$name.json.gz')['input']! as Map<String, Object?>;

  group('two-view pose at once gives the one-at-a-time result, byte for byte', () {
    for (final name in names) {
      test(name, () async {
        final input = inputOfCase(name);
        final (seqFlight, parFlight) = (<int>[], <int>[]);
        final (seqEvents, seq) = await run(input, oneAtATime(replay(input), seqFlight));
        final (parEvents, par) = await run(input, concurrent(replay(input), parFlight));
        expect(seqFlight, [1, 1], reason: 'the reference ran one clip at a time');
        expect(parFlight, [1, 2], reason: 'both clips were in flight together');
        expect(par, seq);
        expect(parEvents.last.runtimeType, seqEvents.last.runtimeType);
        // Pose progress only rises and ends at 1.
        final fractions = [
          for (final e in parEvents)
            if (e case StageProgress(stage: PipelineStage.pose, :final fraction)) fraction,
        ];
        expect(fractions, orderedEquals([...fractions]..sort()));
        expect(fractions.last, 1);
      });
    }
  });

  group('failures are reported as one at a time reports them', () {
    final input = inputOfCase(names.first);
    final cases = {
      'both fail: the frontal failure wins': {
        'frontal': PoseFailureReason.decodeError,
        'lateral': PoseFailureReason.noPose,
      },
      'only the lateral fails': {'lateral': PoseFailureReason.noPose},
      'only the frontal fails': {'frontal': PoseFailureReason.modelLoad},
    };
    for (final MapEntry(key: label, value: fail) in cases.entries) {
      test(label, () async {
        final (seqEvents, seq) = await run(input, oneAtATime(failing(input, fail), []));
        final (parEvents, par) = await run(input, concurrent(failing(input, fail), []));
        expect(seqEvents.last, isA<PipelineFailed>());
        expect(par, seq);
      });
    }
  });

  test('single view: one clip, the same result as before', () async {
    final input = inputOfCase(names.first);
    final (_, seq) = await run(input, oneAtATime(replay(input), []), twoView: false);
    final (_, par) = await run(input, concurrent(replay(input), []), twoView: false);
    expect(par, seq);
  });

  group('the ACLSCREEN_SEQUENTIAL_POSE build flag (D-032 identity check)', () {
    test('is off in normal builds and tests', () => expect(sequentialPoseBuild, isFalse));

    for (final name in names) {
      test('$name: runs the clips one after the other, with the parallel result', () async {
        final input = inputOfCase(name);
        // A runner that would overlap the calls if the pipeline let it.
        final (seqFlight, parFlight) = (<int>[], <int>[]);
        final (_, seq) = await run(input, concurrent(replay(input), seqFlight), sequentialPose: true);
        final (_, par) = await run(input, concurrent(replay(input), parFlight));
        expect(seqFlight, [1, 1], reason: 'the lateral clip started after the frontal one ended');
        expect(parFlight, [1, 2]);
        expect(seq, par);
      });
    }

    test('a failed frontal clip still gives the frontal failure, sequentially', () async {
      final input = inputOfCase(names.first);
      final fail = {'frontal': PoseFailureReason.decodeError, 'lateral': PoseFailureReason.noPose};
      final (_, seq) = await run(input, concurrent(failing(input, fail), []), sequentialPose: true);
      final (_, par) = await run(input, concurrent(failing(input, fail), []));
      expect(seq, par);
    });
  });

  test('positive control: the comparison sees a lateral clip that differs', () async {
    final input = inputOfCase(names.first);
    final swapped = {...input, 'lateral': input['frontal']};
    final (_, seq) = await run(input, oneAtATime(replay(input), []));
    final (_, other) = await run(input, concurrent(replay(swapped), []));
    expect(other, isNot(seq));
  });
}
