/// What the browser reports about this tab: memory, threads, and every
/// request the page has made since it loaded (from the Performance API, so
/// it is the browser's own record, not the app's).
library;

import 'runtime_probe_stub.dart' if (dart.library.js_interop) 'runtime_probe_web.dart' as impl;

class RuntimeSnapshot {
  const RuntimeSnapshot({
    this.heapUsedBytes,
    this.heapLimitBytes,
    this.cpuThreads,
    this.sameOriginRequests = 0,
    this.otherOrigins = const [],
    this.supported = true,
  });

  /// Chrome-only (performance.memory); null elsewhere.
  final int? heapUsedBytes;
  final int? heapLimitBytes;
  final int? cpuThreads;
  final int sameOriginRequests;

  /// Origins other than this page's that the page requested. Expected empty.
  final List<String> otherOrigins;

  /// False outside a browser (tests).
  final bool supported;
}

RuntimeSnapshot readRuntime() => impl.read();
