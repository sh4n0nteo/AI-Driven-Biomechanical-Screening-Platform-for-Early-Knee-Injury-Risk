/// The build being served (D-030 6). tool/build_web.sh writes `build.json` ({"build": hash});
/// the service worker serves it cache-first, so the hash names the cached build that is
/// running. Any other build (flutter run, tests) has none: "development build".
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';
import 'build_info_stub.dart' if (dart.library.js_interop) 'build_info_web.dart' as impl;

final buildIdProvider = FutureProvider<String?>((ref) => impl.readBuildId());

/// What the footer and Runtime details show for [id].
String buildLabelFor(AsyncValue<String?> id) => switch (id) {
  AsyncData(:final value) => value ?? S.buildDevelopment,
  AsyncError() => S.buildDevelopment,
  _ => S.buildChecking,
};
