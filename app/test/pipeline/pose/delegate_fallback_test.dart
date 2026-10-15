import 'package:acl_screening/pipeline/pose/delegate_fallback.dart';
import 'package:acl_screening/pipeline/pose/pose_run.dart';
import 'package:flutter_test/flutter_test.dart';

/// A fake landmarker start-up: records the delegates tried, fails on those in
/// [failOn] with [reason].
class _Starts {
  _Starts({this.failOn = const {}, this.reason = PoseFailureReason.modelLoad});

  final Set<PoseDelegate> failOn;
  final PoseFailureReason reason;
  final tried = <PoseDelegate>[];

  Future<void> call(PoseDelegate d) async {
    tried.add(d);
    if (failOn.contains(d)) throw PoseFailure(reason, '${d.wire} failed');
  }
}

void main() {
  test('GPU starts: GPU runs, no fallback', () async {
    final s = _Starts();
    expect(await startWithFallback(const DelegateChoice.gpu(), s.call), const DelegateChoice.gpu());
    expect(s.tried, [PoseDelegate.gpu]);
  });

  for (final reason in [PoseFailureReason.modelLoad, PoseFailureReason.workerError]) {
    test('GPU fails to start (${reason.wire}): CPU runs, labelled as the GPU-failure fallback', () async {
      final s = _Starts(failOn: {PoseDelegate.gpu}, reason: reason);
      expect(
        await startWithFallback(const DelegateChoice.gpu(), s.call),
        const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.gpuInitFailed),
      );
      expect(s.tried, [PoseDelegate.gpu, PoseDelegate.cpu]);
    });
  }

  test('a CPU choice never tries GPU and keeps its reason', () async {
    final s = _Starts();
    const choice = DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.webgl2Unavailable);
    expect(await startWithFallback(choice, s.call), choice);
    expect(s.tried, [PoseDelegate.cpu]);
  });

  test('other GPU failures are not hidden by a fallback', () async {
    final s = _Starts(failOn: {PoseDelegate.gpu}, reason: PoseFailureReason.decodeError);
    await expectLater(startWithFallback(const DelegateChoice.gpu(), s.call), throwsA(isA<PoseFailure>()));
    expect(s.tried, [PoseDelegate.gpu]);
  });

  test('if CPU fails too, the run fails with the CPU error', () async {
    final s = _Starts(failOn: {PoseDelegate.gpu, PoseDelegate.cpu});
    await expectLater(
      startWithFallback(const DelegateChoice.gpu(), s.call),
      throwsA(isA<PoseFailure>().having((f) => f.detail, 'detail', 'CPU failed')),
    );
  });
}
