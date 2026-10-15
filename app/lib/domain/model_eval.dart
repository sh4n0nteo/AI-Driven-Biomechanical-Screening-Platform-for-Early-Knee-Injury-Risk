/// Model v1 evaluation numbers (D-018): what the app says about how well the
/// estimate agrees with mocap-rule LESS.
///
/// The values live in `shared/model_v1_eval.json`, copied from the model v1
/// README and checked against it by test/policy/model_eval_parity_test.dart.
/// This file only parses them. Like the LESS rules, the app bundles the JSON
/// and installs it before the first frame (no network).
library;

class ModelEvalFormatException implements Exception {
  const ModelEvalFormatException(this.message);

  final String message;

  @override
  String toString() => 'ModelEvalFormatException: $message';
}

/// Mean ± SD of one model's metrics over the repeated resamplings.
class ModelMetrics {
  const ModelMetrics({
    required this.maeMean,
    required this.maeSd,
    required this.iccMean,
    required this.iccSd,
  });

  final double maeMean;
  final double maeSd;
  final double iccMean;
  final double iccSd;
}

/// 95 % Bland–Altman limits of agreement, as signed values of
/// (estimate − reference). The reference value for an estimate e lies in
/// [e − upper, e − lower].
class AgreementLimits {
  const AgreementLimits({required this.bias, required this.lower, required this.upper});

  final double bias;
  final double lower;
  final double upper;
}

/// The rows of the model ladder the app reports (D-017 names).
enum LadderModel { a0, a, aPrime, d }

class ModelEval {
  const ModelEval({
    required this.version,
    required this.sourcePath,
    required this.sourceCommit,
    required this.readmeSha256,
    required this.cutoff,
    required this.subjects,
    required this.resamplings,
    required this.trialsLabelled,
    required this.trialsAtOrAboveCutoff,
    required this.modelTrialsAtOrAboveCutoff,
    required this.models,
    required this.limits,
    required this.checklistBiasTwoView,
    required this.checklistBiasSingleView,
    required this.singleViewEstimateShown,
    required this.singleViewMaeD,
    required this.singleViewMaeA0,
  });

  factory ModelEval.fromJson(Object? json) {
    Never fail(String m) => throw ModelEvalFormatException(m);
    Map<String, Object?> obj(Object? v, String at) =>
        v is Map<String, Object?> ? v : fail('$at: expected an object');
    T field<T>(Map<String, Object?> m, String key, String at) {
      final v = m[key];
      if (v is! T) fail('$at.$key: expected $T, got ${v.runtimeType}');
      return v;
    }

    double num_(Map<String, Object?> m, String key, String at) => field<num>(m, key, at).toDouble();

    final root = obj(json, r'$');
    final source = obj(root['source'], 'source');
    final cohort = obj(root['cohort'], 'cohort');
    final models = obj(root['models'], 'models');
    final loa = obj(root['limitsOfAgreement'], 'limitsOfAgreement');
    final bias = obj(root['checklistBias'], 'checklistBias');
    final single = obj(root['singleView'], 'singleView');

    if (field<String>(loa, 'difference', 'limitsOfAgreement') != 'estimate - reference') {
      fail('limitsOfAgreement.difference: only "estimate - reference" is supported');
    }
    if (field<String>(loa, 'model', 'limitsOfAgreement') != 'D') fail('limitsOfAgreement.model: expected D');

    const keys = {LadderModel.a0: 'A0', LadderModel.a: 'A', LadderModel.aPrime: 'Aprime', LadderModel.d: 'D'};
    ModelMetrics metrics(String key) {
      final m = obj(models[key], 'models.$key');
      return ModelMetrics(
        maeMean: num_(m, 'maeMean', 'models.$key'),
        maeSd: num_(m, 'maeSd', 'models.$key'),
        iccMean: num_(m, 'iccMean', 'models.$key'),
        iccSd: num_(m, 'iccSd', 'models.$key'),
      );
    }

    final limits = AgreementLimits(
      bias: num_(loa, 'bias', 'limitsOfAgreement'),
      lower: num_(loa, 'lower', 'limitsOfAgreement'),
      upper: num_(loa, 'upper', 'limitsOfAgreement'),
    );
    if (!(limits.lower < limits.bias && limits.bias < limits.upper)) {
      fail('limitsOfAgreement: expected lower < bias < upper');
    }

    return ModelEval(
      version: field<String>(root, 'version', r'$'),
      sourcePath: field<String>(source, 'path', 'source'),
      sourceCommit: field<String>(source, 'source_commit', 'source'),
      readmeSha256: RegExp(r'^[0-9a-f]{64}$').hasMatch(field<String>(source, 'readme_sha256', 'source'))
          ? field<String>(source, 'readme_sha256', 'source')
          : fail('source.readme_sha256: expected 64 lowercase hex characters'),
      cutoff: field<int>(root, 'cutoff', r'$'),
      subjects: field<int>(cohort, 'subjects', 'cohort'),
      resamplings: field<int>(cohort, 'resamplings', 'cohort'),
      trialsLabelled: field<int>(cohort, 'trialsLabelled', 'cohort'),
      trialsAtOrAboveCutoff: field<int>(cohort, 'trialsAtOrAboveCutoff', 'cohort'),
      modelTrialsAtOrAboveCutoff: field<int>(cohort, 'modelTrialsAtOrAboveCutoff', 'cohort'),
      models: {for (final e in keys.entries) e.key: metrics(e.value)},
      limits: limits,
      checklistBiasTwoView: num_(bias, 'twoView', 'checklistBias'),
      checklistBiasSingleView: num_(bias, 'singleView', 'checklistBias'),
      singleViewEstimateShown: field<bool>(single, 'estimateShown', 'singleView'),
      singleViewMaeD: num_(single, 'maeD', 'singleView'),
      singleViewMaeA0: num_(single, 'maeA0', 'singleView'),
    );
  }

  final String version;
  final String sourcePath;

  /// Commit of the model v1 results. Provenance only: shown on the
  /// Methodology page, never tested (hashes change on squash or rebase).
  final String sourceCommit;

  /// SHA-256 of the README's bytes; the parity test checks it.
  final String readmeSha256;

  /// The cut-off the evaluation reported at. Must equal the LESS rule file's
  /// cut-off (asserted by a test); the app reads the rule file's.
  final int cutoff;
  final int subjects;
  final int resamplings;
  final int trialsLabelled;
  final int trialsAtOrAboveCutoff;
  final int modelTrialsAtOrAboveCutoff;
  final Map<LadderModel, ModelMetrics> models;

  /// Model D's limits of agreement: the range shown around every estimate.
  final AgreementLimits limits;

  /// Video checklist (model A) bias, checklist − reference; positive = over-count.
  final double checklistBiasTwoView;
  final double checklistBiasSingleView;
  final bool singleViewEstimateShown;
  final double singleViewMaeD;
  final double singleViewMaeA0;

  static ModelEval? _current;

  /// The evaluation in force. The app installs it at start-up from the
  /// bundled asset; tests install it from the same file.
  static ModelEval get current =>
      _current ?? (throw StateError('Model evaluation not loaded: call ModelEval.install first'));

  static void install(ModelEval eval) => _current = eval;
}
