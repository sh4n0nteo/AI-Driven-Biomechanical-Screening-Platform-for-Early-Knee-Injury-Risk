import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:acl_screening/domain/less_rules.dart';
import 'package:acl_screening/domain/model_eval.dart';
import 'package:acl_screening/pipeline/config.dart';
import 'package:acl_screening/pipeline/model/booster.dart';
import 'package:acl_screening/pipeline/real_pipeline.dart';
import 'package:flutter/services.dart';

/// Installs the shared LESS rule set, the model evaluation, the sync constants
/// and the real pipeline's assets (the same files the app bundles), then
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
  final less = LessConfig.fromJson(
    jsonDecode(File('assets/shared/less_rules.json').readAsStringSync()) as Map<String, Object?>,
  );
  RealPipelineAssets.install(
    RealPipelineAssets(
      pipeline: PipelineConfig.fromJson(
        jsonDecode(File('assets/shared/pipeline_config.json').readAsStringSync()) as Map<String, Object?>,
      ),
      less: less,
      booster: Booster.fromJson(
        jsonDecode(File('assets/shared/model_v1c_d.json').readAsStringSync()) as Map<String, Object?>,
        sha256Line: File('assets/shared/model_v1c_d.json.sha256').readAsStringSync(),
        less: less,
      ),
    ),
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
