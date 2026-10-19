import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/startup_failure.dart';
import 'domain/domain.dart';
import 'pipeline/config.dart';
import 'pipeline/model/booster.dart';
import 'pipeline/real_pipeline.dart';

/// Bundled with the app (pubspec assets); a symlink to shared/less_rules.json,
/// the rule file the Python pipeline also reads. Loaded from the app's own
/// origin at start-up, never from the network.
const lessRulesAsset = 'assets/shared/less_rules.json';

/// The shipped model's evaluation numbers (D-018, D-020), bundled the same way.
const modelEvalAsset = 'assets/shared/model_v1_eval.json';

/// Two-view sync constants (D-023), bundled the same way.
const captureSyncAsset = 'assets/shared/capture_sync.json';

/// Pipeline constants (D-006) and the shipped model v1c with its SHA-256
/// (D-022, D-026), bundled the same way. A model file the evaluator refuses
/// stops the app from starting, as a malformed rule file does.
const pipelineConfigAsset = 'assets/shared/pipeline_config.json';
const modelAsset = 'assets/shared/model_v1c_d.json';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await _installBundledFiles();
  } catch (e) {
    // The app still refuses to run on a bad bundled file; it says so instead
    // of leaving the tab blank (D-030 error states).
    runApp(StartupFailure(error: e));
    return;
  }
  runApp(const ProviderScope(child: ScreeningApp()));
}

Future<void> _installBundledFiles() async {
  SyncConfig.install(SyncConfig.fromJson(jsonDecode(await rootBundle.loadString(captureSyncAsset))));
  LessRules.install(LessRules.fromJson(jsonDecode(await rootBundle.loadString(lessRulesAsset))));
  ModelEval.install(ModelEval.fromJson(jsonDecode(await rootBundle.loadString(modelEvalAsset))));
  final lessJson = jsonDecode(await rootBundle.loadString(lessRulesAsset)) as Map<String, Object?>;
  final less = LessConfig.fromJson(lessJson);
  RealPipelineAssets.install(
    RealPipelineAssets(
      pipeline: PipelineConfig.fromJson(
        jsonDecode(await rootBundle.loadString(pipelineConfigAsset)) as Map<String, Object?>,
      ),
      less: less,
      booster: Booster.fromJson(
        jsonDecode(await rootBundle.loadString(modelAsset)) as Map<String, Object?>,
        sha256Line: await rootBundle.loadString('$modelAsset.sha256'),
        less: less,
      ),
    ),
  );
}
