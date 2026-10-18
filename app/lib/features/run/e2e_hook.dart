/// Test hook for the end-to-end parity harness (tool/e2e_parity.mjs, D-027 8):
/// publishes each run's state and the real pipeline's trace on
/// `window.__aclE2E`.
///
/// Compiled in only with `--dart-define=ACLSCREEN_E2E=true`. Without it
/// [e2eHook] is a false constant, dart2js removes the call and everything it
/// reaches, and tool/build_web.sh fails if the string "__aclE2E" survives in
/// the build the network audit checks.
library;

import 'e2e_hook_stub.dart' if (dart.library.js_interop) 'e2e_hook_web.dart' as impl;
import 'run_controller.dart';

const e2eHook = bool.fromEnvironment('ACLSCREEN_E2E');

void publishE2e(RunState state) {
  if (e2eHook) impl.publish(state);
}
