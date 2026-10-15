import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('chooseDelegate (D-020 addendum: GPU default, WASM-CPU fallback)', () {
    test('GPU when WebGL2 is available or unknown', () {
      expect(chooseDelegate(webgl2Available: true), const DelegateChoice.gpu());
      expect(chooseDelegate(webgl2Available: null), const DelegateChoice.gpu());
    });

    test('CPU fallback without WebGL2', () {
      expect(
        chooseDelegate(webgl2Available: false),
        const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.webgl2Unavailable),
      );
    });

    test('?delegate=cpu forces CPU, in any case; asking for GPU never forces it without WebGL2', () {
      for (final o in ['cpu', 'CPU']) {
        expect(
          chooseDelegate(webgl2Available: true, override: o),
          const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.requested),
        );
      }
      expect(chooseDelegate(webgl2Available: true, override: 'GPU'), const DelegateChoice.gpu());
      expect(chooseDelegate(webgl2Available: false, override: 'gpu').delegate, PoseDelegate.cpu);
    });
  });

  group('limits and checklist bias are selected by the delegate that ran', () {
    final e = ModelEval.current;

    test('the default delegate is GPU, and each delegate has its own limits', () {
      expect(e.defaultDelegate, PoseDelegate.gpu);
      final gpu = e.limitsFor(PoseDelegate.gpu);
      final cpu = e.limitsFor(PoseDelegate.cpu);
      expect(identical(gpu, cpu), isFalse);
      expect((gpu.lower, gpu.upper) == (cpu.lower, cpu.upper), isFalse, reason: 'measured separately');
    });

    test('a CPU run gets the CPU limits and checklist bias, never the GPU ones', () {
      for (final d in PoseDelegate.values) {
        expect(e.limitsFor(d), same(e.delegates[d]!.limits));
        expect(e.checklistBiasFor(d, twoView: true), e.delegates[d]!.checklistBiasTwoView);
        expect(e.checklistBiasFor(d, twoView: false), e.delegates[d]!.checklistBiasSingleView);
      }
    });

    test('the displayed name comes from the version', () {
      expect(e.displayName, e.version.replaceAll('-', ' '));
    });
  });

  group('codec validation (HEVC and AV1 get their own fix)', () {
    VideoClip clip(String? codec) => VideoClip(
      name: 'c.mov',
      mimeType: 'video/quicktime',
      sizeBytes: 1,
      view: CameraView.frontal,
      codec: codec,
    );

    test('HEVC (hvc1, hev1, Dolby Vision dvh1/dvhe) is blocked with the HEVC code', () {
      for (final c in ['hvc1', 'hev1', 'dvh1', 'dvhe']) {
        expect(validateClip(clip(c)), [
          const ValidationIssue(
            ValidationCode.unsupportedCodecHevc,
            ValidationSeverity.error,
            view: CameraView.frontal,
          ),
        ], reason: c);
      }
    });

    test('AV1 is blocked with the AV1 code', () {
      expect(validateClip(clip('av01')).single.code, ValidationCode.unsupportedCodecAv1);
    });

    test('each gets a specific fix, not a generic error', () {
      expect(
        S.validationMessage(ValidationCode.unsupportedCodecHevc),
        contains('iPhone: Settings → Camera → Formats → Most Compatible, then record again'),
      );
      expect(S.validationMessage(ValidationCode.unsupportedCodecAv1), contains('Export it as H.264'));
    });

    test('H.264, VP9 and unknown codecs pass', () {
      for (final c in ['avc1', 'avc3', 'vp09', null]) {
        expect(validateClip(clip(c)), isEmpty, reason: '$c');
      }
    });
  });

  test('delegate labels say what ran, why, and when no pose model ran', () {
    Provenance p(DelegateChoice d, {bool ran = true}) => Provenance(
      modelVersion: 'm',
      rulesVersion: 'r',
      backend: 'b',
      isDemo: !ran,
      delegate: d,
      poseRan: ran,
    );
    expect(S.poseDelegateValue(p(const DelegateChoice.gpu())), 'GPU (WebGL2)');
    expect(
      S.poseDelegateValue(
        p(const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.gpuInitFailed)),
      ),
      contains('GPU model failed to start'),
    );
    expect(
      S.poseDelegateValue(
        p(const DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.webgl2Unavailable)),
      ),
      contains('no WebGL2'),
    );
    expect(
      S.poseDelegateValue(p(const DelegateChoice.gpu(), ran: false)),
      endsWith('demo data: no pose model ran'),
    );
    expect(S.poseDelegateShort(p(const DelegateChoice.gpu())), 'GPU');
  });
}
