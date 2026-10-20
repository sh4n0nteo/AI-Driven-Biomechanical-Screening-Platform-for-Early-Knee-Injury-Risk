import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../pipeline/real_pipeline.dart' show sequentialPoseBuild;
import 'e2e_payload.dart';
import 'run_controller.dart';

void publish(RunState state) {
  final r = state.result;
  final payload = <String, Object?>{
    'phase': state.phase.name,
    'failedStage': state.failedStage?.name,
    'error': state.error?.toString(),
    // Which pose scheduling this build has, so compare_dumps can tell the two builds apart.
    'sequentialPose': sequentialPoseBuild,
    if (r != null) 'result': e2eResultPayload(r),
  };
  web.window.setProperty('__aclE2E'.toJS, payload.jsify());
}
