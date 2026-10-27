import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../../domain/capture.dart';
import '../../l10n/strings.dart';
import '../../pipeline/pose/browser_pose_estimator.dart';
import '../../pipeline/pose/pose_run.dart';
import '../runtime/runtime_probe.dart';

/// A symlink to shared/pipeline_config.json, like the other shared assets.
const pipelineConfigAsset = 'assets/shared/pipeline_config.json';

/// Pose parity harness page (D-019). A plain file input (#pose-input, for
/// Playwright's setInputFiles) runs [BrowserPoseEstimator] on the chosen clip
/// and publishes the result on `window.__aclPose`:
///   {state: 'idle' | 'running' | 'done' | 'failed', elapsedMs, result | failure}
/// Everything stays in this tab's memory; nothing is downloaded or stored.
class PoseDevPage extends StatefulWidget {
  const PoseDevPage({super.key, this.delegate});

  /// The route's `delegate` query (CPU or GPU, any case); default GPU (D-020).
  final String? delegate;

  @override
  State<PoseDevPage> createState() => _PoseDevPageState();
}

class _PoseDevPageState extends State<PoseDevPage> {
  final input = web.HTMLInputElement();
  String state = 'idle';

  @override
  void initState() {
    super.initState();
    input
      ..type = 'file'
      ..id = 'pose-input'
      ..style.cssText = 'position:fixed;left:8px;bottom:8px;z-index:10';
    input.addEventListener('change', ((web.Event _) => unawaited(_run())).toJS);
    web.document.body!.append(input);
    _publish({'state': state});
  }

  @override
  void dispose() {
    input.remove();
    super.dispose();
  }

  Future<void> _run() async {
    final file = input.files?.item(0);
    if (file == null) return;
    setState(() => state = 'running');
    _publish({'state': state});
    final config = jsonDecode(await rootBundle.loadString(pipelineConfigAsset)) as Map<String, Object?>;
    final constants = config['constants']! as Map<String, Object?>;
    final target = (constants['TARGET_SHORT_EDGE_PX']! as Map<String, Object?>)['value']! as int;
    final estimator = BrowserPoseEstimator(
      targetShortEdge: target,
      choice: chooseDelegate(webgl2Available: readRuntime().webgl2Available, override: widget.delegate),
    );
    final t0 = web.window.performance.now();
    try {
      final r = await estimator.run(file);
      state = 'done';
      _publish({
        'state': state,
        'elapsedMs': web.window.performance.now() - t0,
        'result': {
          'frames': r.frames,
          'timestampsMs': r.timestampsMs,
          'detected': r.detected,
          'landmarks': r.landmarks,
          'world': r.world,
          'inferMs': r.inferMs,
          'modelLoadMs': r.modelLoadMs,
          'fps': r.fps,
          'sourceFps': r.sourceFps,
          'decimation': r.decimation,
          'width': r.width,
          'height': r.height,
          'delegate': r.delegate.delegate.wire,
          'fallback': r.delegate.fallback?.name,
        },
      });
    } on PoseFailure catch (f) {
      state = 'failed';
      _publish({
        'state': state,
        'elapsedMs': web.window.performance.now() - t0,
        'failure': {
          'reason': f.reason.wire,
          'detail': f.detail,
          'delegate': f.delegate?.delegate.wire,
          'fallback': f.delegate?.fallback?.name,
          if (codecIssue(f.codec) case final code?) 'fix': S.validationMessage(code),
        },
      });
    }
    if (mounted) setState(() {});
  }

  void _publish(Map<String, Object?> value) => globalContext.setProperty('__aclPose'.toJS, value.jsify());

  @override
  Widget build(BuildContext context) => Center(child: Text(state));
}
