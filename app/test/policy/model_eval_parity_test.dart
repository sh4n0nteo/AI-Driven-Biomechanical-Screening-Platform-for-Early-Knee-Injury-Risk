import 'dart:convert';
import 'dart:io';

import 'package:acl_screening/domain/domain.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// shared/model_v1_eval.json is a copy of the model v1 README's numbers
/// (D-018). This test parses the README itself and fails on any drift, so the
/// app can never show a number the evaluation did not produce.
///
/// Paths are relative to app/ (where `flutter test` runs).
void main() {
  final eval = ModelEval.current;
  final readmeBytes = File('../${eval.sourcePath}').readAsBytesSync();
  final readme = utf8.decode(readmeBytes).replaceAll('−', '-').replaceAll('**', '');
  final d015 = File(
    '../decisions/D-015-target-and-label-name.md',
  ).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

  /// Rows of the markdown table under the heading starting with [heading],
  /// as trimmed cells.
  List<List<String>> table(String heading) {
    final start = readme.indexOf(heading);
    // Runs at load time for the ladder table, so it throws instead of expect().
    if (start < 0) throw StateError('README heading "$heading" not found');
    final rows = <List<String>>[];
    var inTable = false;
    for (final line in const LineSplitter().convert(readme.substring(start)).skip(1)) {
      if (line.startsWith('|')) {
        inTable = true;
        final cells = line.split('|').map((c) => c.trim()).toList();
        rows.add(cells.sublist(1, cells.length - 1));
      } else if (inTable) {
        break;
      }
    }
    return rows.skip(2).toList(); // header and separator
  }

  final meanSd = RegExp(r'^([+-]?\d+(?:\.\d+)?) ± (\d+(?:\.\d+)?)$');
  final blandAltman = RegExp(r'^([+-]?\d+\.\d+) \[([+-]?\d+\.\d+), ([+-]?\d+\.\d+)\]$');
  (double, double) parseMeanSd(String cell) {
    final m = meanSd.firstMatch(cell);
    expect(m, isNotNull, reason: 'not "mean ± SD": $cell');
    return (double.parse(m!.group(1)!), double.parse(m.group(2)!));
  }

  (double, double, double) parseBa(String cell) {
    final m = blandAltman.firstMatch(cell);
    expect(m, isNotNull, reason: 'not "bias [lower, upper]": $cell');
    return (double.parse(m!.group(1)!), double.parse(m.group(2)!), double.parse(m.group(3)!));
  }

  // Ladder, two_view: | Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] |
  final ladder = {for (final r in table('### Ladder, two_view')) r[0].split(' ').first: r};
  const names = {LadderModel.a0: 'A0', LadderModel.a: 'A', LadderModel.aPrime: 'A′', LadderModel.d: 'D'};

  group('JSON matches the model v1 README', () {
    for (final MapEntry(key: model, value: name) in names.entries) {
      test('$name: MAE and ICC (mean ± SD)', () {
        final row = ladder[name];
        expect(row, isNotNull, reason: 'no ladder row for $name');
        final m = eval.models[model]!;
        expect((m.maeMean, m.maeSd), parseMeanSd(row![1]));
        expect((m.iccMean, m.iccSd), parseMeanSd(row[3]));
      });
    }

    test("D's limits of agreement, signed and asymmetric as reported", () {
      final (bias, lower, upper) = parseBa(ladder['D']![4]);
      expect(eval.limits.bias, bias);
      expect(eval.limits.lower, lower);
      expect(eval.limits.upper, upper);
    });

    test('checklist bias (model A) in both views, from the frozen baselines table', () {
      final rows = table('### Baselines');
      final a = {for (final r in rows.where((r) => r[1] == 'A checklist' || r[1] == 'A')) r[0]: r};
      expect(eval.checklistBiasTwoView, parseBa(a['two_view']![5]).$1);
      expect(eval.checklistBiasSingleView, parseBa(a['single_view']![5]).$1);
    });

    test('single view: D equals the training mean, so no estimate is shown', () {
      final rows = {for (final r in table('### Single view')) r[0]: r};
      expect(eval.singleViewMaeD, parseMeanSd(rows['D']![1]).$1);
      expect(eval.singleViewMaeA0, parseMeanSd(rows['A0']![1]).$1);
      expect(readme, contains('Single-view D equals the training mean'));
      expect(eval.singleViewEstimateShown, isFalse);
    });

    test('cohort: subjects, resamplings, positives, and no trial estimated at the cut-off', () {
      expect(readme, contains('${eval.subjects} subjects'));
      expect(readme, contains('mean ± SD over ${eval.resamplings} repeats'));
      expect(readme, contains('${eval.trialsAtOrAboveCutoff} trials are positive at ≥ ${eval.cutoff}'));
      expect(eval.modelTrialsAtOrAboveCutoff, 0);
      expect(readme, contains('| C, D, E | 0 / 0 / 5 in every repeat |'), reason: 'D: 0 TP and 0 FP at ≥ 5');
      // The labelled-trial count is the label set's, stated in D-015.
      expect(
        d015,
        contains(
          '${eval.trialsAtOrAboveCutoff} / ${eval.trialsLabelled} mocap trials are positive at LESS ≥ ${eval.cutoff}',
        ),
      );
    });
  });

  test('the evaluated cut-off is the LESS rule file cut-off', () {
    expect(eval.cutoff, lessThreshold);
  });

  test('README is the one these numbers were checked against (SHA-256 of its bytes)', () {
    // A content hash, not a git commit: it survives shallow clones, squash and
    // rebase merges, and changes exactly when the README does.
    expect(
      sha256.convert(readmeBytes).toString(),
      eval.readmeSha256,
      reason: 'README changed: re-check the numbers, then update readme_sha256',
    );
  });

  test('the loader rejects limits in the other sign convention', () {
    final json =
        jsonDecode(File('assets/shared/model_v1_eval.json').readAsStringSync()) as Map<String, Object?>;
    (json['limitsOfAgreement']! as Map<String, Object?>)['difference'] = 'reference - estimate';
    expect(() => ModelEval.fromJson(json), throwsA(isA<ModelEvalFormatException>()));
  });
}
