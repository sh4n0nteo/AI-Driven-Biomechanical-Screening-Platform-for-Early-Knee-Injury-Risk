import 'dart:convert';

import '../domain/domain.dart';
import '../pipeline/config.dart';
import '../pipeline/model/booster.dart';
import '../pipeline/real_pipeline.dart';

/// Bundled with the app (pubspec assets); symlinks to shared/, the files the
/// Python pipeline also reads. Loaded from the app's own origin at start-up,
/// never from the network.
const lessRulesAsset = 'assets/shared/less_rules.json';

/// The shipped model's evaluation numbers (D-018, D-020).
const modelEvalAsset = 'assets/shared/model_v1_eval.json';

/// Two-view sync constants (D-023).
const captureSyncAsset = 'assets/shared/capture_sync.json';

/// Pipeline constants (D-006) and the shipped model v1c with its SHA-256
/// (D-022, D-026). A model file the evaluator refuses stops the app from
/// starting, as a malformed rule file does.
const pipelineConfigAsset = 'assets/shared/pipeline_config.json';
const modelAsset = 'assets/shared/model_v1c_d.json';

/// Parses and installs every bundled file. [read] returns a file's text by
/// asset path: the asset bundle in the app, the file system in tests.
Future<void> installBundledFiles(Future<String> Function(String path) read) async {
  Future<Object?> json(String path) async => jsonDecode(await read(path));
  final lessJson = await json(lessRulesAsset);
  SyncConfig.install(SyncConfig.fromJson(await json(captureSyncAsset)));
  LessRules.install(LessRules.fromJson(lessJson));
  ModelEval.install(ModelEval.fromJson(await json(modelEvalAsset)));
  final less = LessConfig.fromJson(lessJson! as Map<String, Object?>);
  RealPipelineAssets.install(
    RealPipelineAssets(
      pipeline: PipelineConfig.fromJson((await json(pipelineConfigAsset))! as Map<String, Object?>),
      less: less,
      booster: Booster.fromJson(
        (await json(modelAsset))! as Map<String, Object?>,
        sha256Line: await read('$modelAsset.sha256'),
        less: less,
      ),
    ),
  );
}
