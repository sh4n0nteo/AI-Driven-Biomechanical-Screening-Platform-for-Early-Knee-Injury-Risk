import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// `build.json` from this origin (through the service worker when one is active), or null when
/// the build has none.
Future<String?> readBuildId() async {
  try {
    final res = await web.window.fetch('build.json'.toJS).toDart;
    if (!res.ok) return null;
    final body = jsonDecode((await res.text().toDart).toDart);
    return body is Map && body['build'] is String ? body['build'] as String : null;
  } catch (_) {
    return null;
  }
}
