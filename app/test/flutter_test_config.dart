import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:acl_screening/domain/less_rules.dart';
import 'package:acl_screening/domain/model_eval.dart';
import 'package:acl_screening/pipeline/config.dart' show SyncConfig;
import 'package:flutter/services.dart';

/// Installs the shared LESS rule set and the model v1 evaluation (the same
/// files the app bundles), then
/// loads the bundled Inter and JetBrains Mono into the test engine so layout
/// tests measure real glyph widths instead of the square "Ahem" test font.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  SyncConfig.install(
    SyncConfig.fromJson(jsonDecode(File('assets/shared/capture_sync.json').readAsStringSync())),
  );
  LessRules.install(LessRules.fromJson(jsonDecode(File('assets/shared/less_rules.json').readAsStringSync())));
  ModelEval.install(
    ModelEval.fromJson(jsonDecode(File('assets/shared/model_v1_eval.json').readAsStringSync())),
  );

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
