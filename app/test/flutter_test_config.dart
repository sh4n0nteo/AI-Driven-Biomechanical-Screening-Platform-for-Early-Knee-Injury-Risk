import 'dart:async';
import 'dart:io';

import 'package:acl_screening/app/bundled_files.dart';
import 'package:flutter/services.dart';

/// Installs the shared LESS rule set, the model evaluation, the sync constants
/// and the real pipeline's assets (the same files the app bundles), then
/// loads the bundled Inter and JetBrains Mono into the test engine so layout
/// tests measure real glyph widths instead of the square "Ahem" test font.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await installBundledFiles((path) async => File(path).readAsStringSync());

  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    }
    await loader.load();
  }

  await load('Inter', [
    'assets/fonts/inter/Inter-Regular.ttf',
    'assets/fonts/inter/Inter-Medium.ttf',
    'assets/fonts/inter/Inter-SemiBold.ttf',
  ]);
  await load('JetBrainsMono', [
    'assets/fonts/jetbrains_mono/JetBrainsMono-Regular.ttf',
    'assets/fonts/jetbrains_mono/JetBrainsMono-Medium.ttf',
  ]);
  await testMain();
}
