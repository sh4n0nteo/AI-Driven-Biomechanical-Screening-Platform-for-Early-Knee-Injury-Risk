import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'runtime_probe.dart';

RuntimeSnapshot read() {
  final origin = web.window.location.origin;
  var same = 0;
  final others = <String>{};
  final entries = web.window.performance.getEntriesByType('resource').toDart;
  for (final e in entries) {
    final uri = Uri.tryParse(e.name);
    if (uri == null || uri.scheme == 'blob' || uri.scheme == 'data') continue;
    if (uri.origin == origin) {
      same++;
    } else {
      others.add(uri.origin);
    }
  }
  // Navigation (the page itself) is same-origin by definition.
  same += web.window.performance.getEntriesByType('navigation').length;

  int? heapUsed;
  int? heapLimit;
  final memory = (web.window.performance as JSObject).getProperty<JSObject?>('memory'.toJS);
  if (memory != null) {
    heapUsed = memory.getProperty<JSNumber?>('usedJSHeapSize'.toJS)?.toDartInt;
    heapLimit = memory.getProperty<JSNumber?>('jsHeapSizeLimit'.toJS)?.toDartInt;
  }

  bool? webgl2;
  try {
    webgl2 = web.OffscreenCanvas(1, 1).getContext('webgl2') != null;
  } catch (_) {
    webgl2 = false;
  }

  return RuntimeSnapshot(
    webgl2Available: webgl2,
    heapUsedBytes: heapUsed,
    heapLimitBytes: heapLimit,
    cpuThreads: web.window.navigator.hardwareConcurrency,
    sameOriginRequests: same,
    otherOrigins: others.toList()..sort(),
  );
}
