/// The shipped model's evaluation numbers (D-018, D-020): what the app says
/// about how well the estimate agrees with mocap-rule LESS.
///
/// The values live in `shared/model_v1_eval.json`. Every block names the
/// README that measured its numbers and that README's SHA-256;
/// test/policy/model_eval_parity_test.dart checks each number against its
/// README. This file only parses them. Like the LESS rules, the app bundles
/// the JSON and installs it before the first frame (no network). Nothing here
/// states a result: text and tests derive conclusions from the numbers.
library;

import 'pose_delegate.dart';

class ModelEvalFormatException implements Exception {
  const ModelEvalFormatException(this.message);

  final String message;

  @override
  String toString() => 'ModelEvalFormatException: $message';
}

/// The README a block of numbers was copied from.
class SourceRef {
  const SourceRef({required this.path, required this.readmeSha256});

  /// Repository-relative path.
  final String path;

  /// SHA-256 of the README's bytes; the parity test checks it.
  final String readmeSha256;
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

  /// Half the width of the range, in points.
  double get halfWidth => (upper - lower) / 2;
}

/// What was measured on one pose delegate's landmarks.
class DelegateEval {
  const DelegateEval({
    required this.source,
    required this.limits,
    required this.checklistBiasTwoView,
    required this.checklistBiasSingleView,
    required this.rows,
  });

  final SourceRef source;

  /// Two-view rows (trials) this delegate's numbers were measured on.
  final int rows;

  /// Model D's limits of agreement on this delegate: the range shown around
  /// every estimate a run on this delegate makes.
  final AgreementLimits limits;

  /// Video checklist (model A) bias on this delegate, checklist − reference;
  /// positive = over-count.
  final double checklistBiasTwoView;
  final double checklistBiasSingleView;
}

/// The subject-level permutation test for model D (D-017).
class Significance {
  const Significance({
    required this.source,
    required this.pValue,
    required this.permutations,
    required this.measuredOn,
    required this.rows,
    required this.maeD,
    required this.maeA0,
  });

  final SourceRef source;

  /// Two-view rows the test ran on, and D's and the training mean's MAE on
  /// them (the numbers the p-value belongs to).
  final int rows;
  final double maeD;
  final double maeA0;
  final double pValue;
  final int permutations;

  /// The delegate whose landmarks the test ran on.
  final PoseDelegate measuredOn;
}

/// The rows of the model ladder the app reports (D-017 names).
enum LadderModel { a0, a, aPrime, d }

/// How a model's average error compares with the training average, at the
/// two decimals the app shows.
enum VersusAverage { better, equal, worse }

class ModelEval {
  const ModelEval({
    required this.version,
    required this.sourceCommit,
    required this.cutoff,
    required this.defaultDelegate,
    required this.cohortSource,
    required this.subjects,
    required this.resamplings,
    required this.trialsLabelled,
    required this.trialsAtOrAboveCutoff,
    required this.modelTrialsAtOrAboveCutoff,
    required this.modelsSource,
    required this.modelsRows,
    required this.models,
    this.cpuOnSameRowsMaeD,
    this.cpuOnSameRowsIccD,
    required this.delegates,
    this.twoViewCpuReviewBias,
    required this.singleViewSource,
    required this.singleViewRows,
    required this.singleViewEstimateShown,
    required this.singleViewMaeD,
    required this.singleViewMaeA0,
    required this.significance,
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
    PoseDelegate delegate(String key, String at) => PoseDelegate.values.firstWhere(
      (d) => d.key == key,
      orElse: () => fail('$at: unknown delegate "$key"'),
    );
    SourceRef source(Map<String, Object?> block, String at) {
      final s = obj(block['source'], '$at.source');
      final sha = field<String>(s, 'readme_sha256', '$at.source');
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
        fail('$at.source.readme_sha256: expected 64 lowercase hex characters');
      }
      return SourceRef(path: field<String>(s, 'path', '$at.source'), readmeSha256: sha);
    }

    final root = obj(json, r'$');
    final cohort = obj(root['cohort'], 'cohort');
    final models = obj(root['models'], 'models');
    final single = obj(root['singleView'], 'singleView');
    final defaultDelegate = delegate(field<String>(root, 'default', r'$'), 'default');
    // Only a default other than the training delegate (CPU) has a same-row comparison.
    final sameRows = defaultDelegate == PoseDelegate.cpu
        ? null
        : obj(models['cpuOnSameRows'], 'models.cpuOnSameRows');
    final sig = obj(root['significance'], 'significance');
    final delegatesJson = obj(root['delegates'], 'delegates');
    double? reviewBias;
    if (root.containsKey('checklistReview')) {
      final review = obj(root['checklistReview'], 'checklistReview');
      final trials = field<int>(review, 'trials', 'checklistReview');
      final cpu = obj(delegatesJson['cpu'], 'delegates.cpu');
      if (trials <= 0 || trials != field<int>(cpu, 'rows', 'delegates.cpu')) {
        fail('checklistReview.trials: expected the number of included CPU two-view trials');
      }
      reviewBias = field<int>(review, 'totalExcessPoints', 'checklistReview') / trials;
    }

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

    DelegateEval delegateEval(PoseDelegate d) {
      final at = 'delegates.${d.key}';
      final block = obj(delegatesJson[d.key], at);
      final loa = obj(block['limitsOfAgreement'], '$at.limitsOfAgreement');
      final bias = obj(block['checklistBias'], '$at.checklistBias');
      if (field<String>(loa, 'difference', '$at.limitsOfAgreement') != 'estimate - reference') {
        fail('$at.limitsOfAgreement.difference: only "estimate - reference" is supported');
      }
      if (field<String>(loa, 'model', '$at.limitsOfAgreement') != 'D') {
        fail('$at.limitsOfAgreement.model: expected D');
      }
      final limits = AgreementLimits(
        bias: num_(loa, 'bias', '$at.limitsOfAgreement'),
        lower: num_(loa, 'lower', '$at.limitsOfAgreement'),
        upper: num_(loa, 'upper', '$at.limitsOfAgreement'),
      );
      if (!(limits.lower < limits.bias && limits.bias < limits.upper)) {
        fail('$at.limitsOfAgreement: expected lower < bias < upper');
      }
      return DelegateEval(
        source: source(block, at),
        limits: limits,
        checklistBiasTwoView: num_(bias, 'twoView', '$at.checklistBias'),
        checklistBiasSingleView: num_(bias, 'singleView', '$at.checklistBias'),
        rows: field<int>(block, 'rows', at),
      );
    }

    return ModelEval(
      version: field<String>(root, 'version', r'$'),
      sourceCommit: field<String>(root, 'source_commit', r'$'),
      cutoff: field<int>(root, 'cutoff', r'$'),
      defaultDelegate: defaultDelegate,
      cohortSource: source(cohort, 'cohort'),
      subjects: field<int>(cohort, 'subjects', 'cohort'),
      resamplings: field<int>(cohort, 'resamplings', 'cohort'),
      trialsLabelled: field<int>(cohort, 'trialsLabelled', 'cohort'),
      trialsAtOrAboveCutoff: field<int>(cohort, 'trialsAtOrAboveCutoff', 'cohort'),
      modelTrialsAtOrAboveCutoff: field<int>(cohort, 'modelTrialsAtOrAboveCutoff', 'cohort'),
      modelsSource: source(models, 'models'),
      modelsRows: field<int>(models, 'rows', 'models'),
      models: {for (final e in keys.entries) e.key: metrics(e.value)},
      cpuOnSameRowsMaeD: sameRows == null ? null : num_(sameRows, 'maeMean', 'models.cpuOnSameRows'),
      cpuOnSameRowsIccD: sameRows == null ? null : num_(sameRows, 'iccMean', 'models.cpuOnSameRows'),
      delegates: {for (final d in PoseDelegate.values) d: delegateEval(d)},
      twoViewCpuReviewBias: reviewBias,
      singleViewSource: source(single, 'singleView'),
      singleViewRows: field<int>(single, 'rows', 'singleView'),
      singleViewEstimateShown: field<bool>(single, 'estimateShown', 'singleView'),
      singleViewMaeD: num_(single, 'maeD', 'singleView'),
      singleViewMaeA0: num_(single, 'maeA0', 'singleView'),
      significance: Significance(
        source: source(sig, 'significance'),
        pValue: num_(sig, 'pValue', 'significance'),
        permutations: field<int>(sig, 'permutations', 'significance'),
        measuredOn: delegate(field<String>(sig, 'measuredOn', 'significance'), 'significance.measuredOn'),
        rows: field<int>(sig, 'rows', 'significance'),
        maeD: num_(sig, 'maeD', 'significance'),
        maeA0: num_(sig, 'maeA0', 'significance'),
      ),
    );
  }

  /// e.g. "model-v1c"; shown as [displayName].
  final String version;

  /// Commit of the results. Provenance only: shown on the Methodology page,
  /// never tested (hashes change on squash or rebase).
  final String sourceCommit;

  /// The cut-off the evaluation reported at. Must equal the LESS rule file's
  /// cut-off (asserted by a test); the app reads the rule file's.
  final int cutoff;

  /// The delegate the app runs unless it has to fall back (D-020 addendum).
  final PoseDelegate defaultDelegate;

  final SourceRef cohortSource;
  final int subjects;
  final int resamplings;
  final int trialsLabelled;
  final int trialsAtOrAboveCutoff;

  /// Test jumps the model estimated at or above the cut-off (TP + FP), per
  /// repeat. A count, not a conclusion: text states whatever it is.
  final int modelTrialsAtOrAboveCutoff;

  /// The ladder rows (measured on the default delegate's landmarks).
  final SourceRef modelsSource;

  /// Two-view rows (trials) the ladder was measured on.
  final int modelsRows;
  final Map<LadderModel, ModelMetrics> models;

  /// Model D on the training delegate's (CPU) features of the same rows as
  /// [models]: what the default delegate's numbers are compared with. Null
  /// when the default is CPU itself (D-032: CPU since the d032 detector).
  final double? cpuOnSameRowsMaeD;
  final double? cpuOnSameRowsIccD;

  final Map<PoseDelegate, DelegateEval> delegates;

  /// Mean checklist minus reference on complete CPU pairs, at full precision.
  /// Older evaluation assets have no frame-review calibration.
  final double? twoViewCpuReviewBias;

  final SourceRef singleViewSource;
  final int singleViewRows;
  final bool singleViewEstimateShown;
  final double singleViewMaeD;
  final double singleViewMaeA0;

  final Significance significance;

  /// "model v1c" for version "model-v1c".
  String get displayName => version.replaceAll('-', ' ');

  /// The range a run on [delegate] shows.
  AgreementLimits limitsFor(PoseDelegate delegate) => delegates[delegate]!.limits;

  /// The video checklist's bias for a run on [delegate].
  double checklistBiasFor(PoseDelegate delegate, {required bool twoView}) =>
      twoView ? delegates[delegate]!.checklistBiasTwoView : delegates[delegate]!.checklistBiasSingleView;

  /// Model D against the training average (model A0), two-view, at two decimals.
  VersusAverage get twoViewVersusAverage =>
      _versus(models[LadderModel.d]!.maeMean, models[LadderModel.a0]!.maeMean);

  /// The bias-corrected checklist (A′) against the training average, two-view.
  VersusAverage get aPrimeVersusAverage =>
      _versus(models[LadderModel.aPrime]!.maeMean, models[LadderModel.a0]!.maeMean);

  /// Model D against the training average with one camera, at two decimals.
  VersusAverage get singleViewVersusAverage => _versus(singleViewMaeD, singleViewMaeA0);

  static VersusAverage _versus(double model, double average) {
    final m = (model * 100).round();
    final a = (average * 100).round();
    return m < a
        ? VersusAverage.better
        : m == a
        ? VersusAverage.equal
        : VersusAverage.worse;
  }

  static ModelEval? _current;

  /// The evaluation in force. The app installs it at start-up from the
  /// bundled asset; tests install it from the same file.
  static ModelEval get current =>
      _current ?? (throw StateError('Model evaluation not loaded: call ModelEval.install first'));

  static void install(ModelEval eval) => _current = eval;
}
