import 'dart:convert';
import 'dart:io';

import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// shared/model_v1_eval.json holds the shipped model's numbers (D-018, D-020).
/// Every block names the README that measured it; this test parses each README
/// and fails on any drift, so the app can never show a number the evaluation
/// did not produce. It hard-codes no result: where the app states a
/// conclusion (better or worse than the average, significant or not, how many
/// estimates reached the cut-off), it checks that the text says what the
/// numbers say.
///
/// Paths are relative to app/ (where `flutter test` runs).
void main() {
  final eval = ModelEval.current;
  final d015 = File(
    '../decisions/D-015-target-and-label-name.md',
  ).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

  final cache = <String, String>{};
  String readme(SourceRef s) => cache.putIfAbsent(
    s.path,
    () => utf8.decode(File('../${s.path}').readAsBytesSync()).replaceAll('−', '-').replaceAll('**', ''),
  );

  /// Rows of the first markdown table under the heading starting with [heading].
  List<List<String>> table(String text, String heading) {
    final start = text.indexOf(heading);
    if (start < 0) throw StateError('README heading "$heading" not found');
    final rows = <List<String>>[];
    var inTable = false;
    for (final line in const LineSplitter().convert(text.substring(start)).skip(1)) {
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

  final meanSd = RegExp(r'^([+-]?\d+(?:\.\d+)?) ± (\d+(?:\.\d+)?)');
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

  Map<String, List<String>> ladderOf(SourceRef s) => {
    for (final r in table(readme(s), '### Ladder, two_view')) r[0].split(' ').first: r,
  };

  VersusAverage versus(double model, double average) {
    final m = (model * 100).round();
    final a = (average * 100).round();
    return m < a
        ? VersusAverage.better
        : m == a
        ? VersusAverage.equal
        : VersusAverage.worse;
  }

  group('every block matches the README its source names', () {
    final sources = {
      eval.cohortSource,
      eval.modelsSource,
      eval.singleViewSource,
      eval.significance.source,
      for (final d in eval.delegates.values) d.source,
    };
    for (final s in sources) {
      test('${s.path}: the SHA-256 of its bytes', () {
        // A content hash, not a git commit: it changes exactly when the README does.
        expect(
          sha256.convert(File('../${s.path}').readAsBytesSync()).toString(),
          s.readmeSha256,
          reason: 'README changed: re-check the numbers, then update readme_sha256',
        );
      });
    }

    const names = {LadderModel.a0: 'A0', LadderModel.a: 'A', LadderModel.aPrime: 'A′', LadderModel.d: 'D'};
    for (final MapEntry(key: model, value: name) in names.entries) {
      test('models.$name: MAE and ICC (mean ± SD)', () {
        final row = ladderOf(eval.modelsSource)[name];
        expect(row, isNotNull, reason: 'no ladder row for $name');
        final m = eval.models[model]!;
        expect((m.maeMean, m.maeSd), parseMeanSd(row![1]));
        expect((m.iccMean, m.iccSd), parseMeanSd(row[3]));
      });
    }

    for (final MapEntry(key: d, value: de) in eval.delegates.entries) {
      test('delegates.${d.key}: D\'s limits of agreement and the checklist bias in both views', () {
        final (bias, lower, upper) = parseBa(ladderOf(de.source)['D']![4]);
        expect((de.limits.bias, de.limits.lower, de.limits.upper), (bias, lower, upper));
        final rows = table(readme(de.source), '### Baselines');
        final a = {for (final r in rows.where((r) => r[1] == 'A checklist' || r[1] == 'A')) r[0]: r};
        expect(de.checklistBiasTwoView, parseBa(a['two_view']![5]).$1);
        expect(de.checklistBiasSingleView, parseBa(a['single_view']![5]).$1);
      });
    }

    test('singleView: D and the training mean with one camera', () {
      final rows = {for (final r in table(readme(eval.singleViewSource), '### Single view')) r[0]: r};
      expect(eval.singleViewMaeD, parseMeanSd(rows['D']![1]).$1);
      expect(eval.singleViewMaeA0, parseMeanSd(rows['A0']![1]).$1);
    });

    test('cohort: subjects, resamplings, positives, estimates at or above the cut-off', () {
      final text = readme(eval.cohortSource);
      expect(text, contains('${eval.subjects} subjects'));
      expect(text, contains('mean ± SD over ${eval.resamplings} repeats'));
      expect(text, contains('${eval.trialsAtOrAboveCutoff} trials are positive at ≥ ${eval.cutoff}'));
      // TP + FP of model D at the cut-off, from the README's binary read-out row.
      final counts = RegExp(r'^(\d+(?:\.\d+)?) / (\d+(?:\.\d+)?) / (\d+(?:\.\d+)?)');
      final row = const LineSplitter()
          .convert(text)
          .where((l) => l.startsWith('|'))
          .map((l) => l.split('|').map((c) => c.trim()).toList())
          .firstWhere((c) => c.length > 2 && c[1].split(', ').contains('D') && counts.hasMatch(c[2]));
      final m = counts.firstMatch(row[2])!;
      expect(
        eval.modelTrialsAtOrAboveCutoff,
        (double.parse(m.group(1)!) + double.parse(m.group(2)!)).round(),
      );
      // The labelled-trial count is the label set's, stated in D-015.
      expect(
        d015,
        contains(
          '${eval.trialsAtOrAboveCutoff} / ${eval.trialsLabelled} mocap trials are positive at LESS ≥ ${eval.cutoff}',
        ),
      );
    });

    // "46 rows, 9 subjects" / "(browser CPU, aligned, 48 rows)" / "54 rows, = v1b".
    bool statesRows(SourceRef s, int rows) =>
        RegExp('(^|[ (])$rows rows[,)]').hasMatch(readme(s).replaceAll(RegExp(r'\s+'), ' '));

    test('row counts: each block names the rows its README measured on', () {
      expect(statesRows(eval.modelsSource, eval.modelsRows), isTrue, reason: 'models.rows');
      for (final MapEntry(key: d, value: de) in eval.delegates.entries) {
        expect(statesRows(de.source, de.rows), isTrue, reason: 'delegates.${d.key}.rows');
      }
      expect(statesRows(eval.singleViewSource, eval.singleViewRows), isTrue, reason: 'singleView.rows');
      expect(
        statesRows(eval.significance.source, eval.significance.rows),
        isTrue,
        reason: 'significance.rows',
      );
      // The ladder block and the default delegate's limits come from the same rows.
      expect(eval.modelsRows, eval.delegates[eval.defaultDelegate]!.rows);
    });

    test('significance: D and the training mean on the rows the test ran on', () {
      final ladder = ladderOf(eval.significance.source);
      expect(eval.significance.maeD, parseMeanSd(ladder['D']![1]).$1);
      expect(eval.significance.maeA0, parseMeanSd(ladder['A0']![1]).$1);
      expect(eval.significance.rows, eval.delegates[eval.significance.measuredOn]!.rows);
    });

    test('models.cpuOnSameRows: D on CPU vs default-delegate features of the same rows', () {
      // Only a default other than CPU, the training delegate, has the comparison.
      expect(eval.cpuOnSameRowsMaeD == null, eval.defaultDelegate == PoseDelegate.cpu);
      if (eval.cpuOnSameRowsMaeD == null) return;
      final rows = {
        for (final r in table(readme(eval.modelsSource), '### v1c on CPU vs GPU features')) r[0]: r,
      };
      expect(eval.cpuOnSameRowsMaeD, parseMeanSd(rows['D MAE']![1]).$1);
      expect(eval.cpuOnSameRowsIccD, parseMeanSd(rows['D ICC(2,1)']![1]).$1);
      // The other column is the ladder's own D row.
      expect(eval.models[LadderModel.d]!.maeMean, parseMeanSd(rows['D MAE']![2]).$1);
      expect(eval.models[LadderModel.d]!.iccMean, parseMeanSd(rows['D ICC(2,1)']![2]).$1);
    });

    test('significance: p and the number of permutations, on the delegate it names', () {
      final text = readme(eval.significance.source);
      expect(text, contains('p = ${eval.significance.pValue.toStringAsFixed(3)}'));
      expect(text, contains('${eval.significance.permutations} subject-level permutations'));
      expect(eval.delegates[eval.significance.measuredOn]!.source.path, eval.significance.source.path);
    });
  });

  group('app text states what the numbers say', () {
    test('model D vs the training average (two-view), from the README rows', () {
      final ladder = ladderOf(eval.modelsSource);
      final want = versus(parseMeanSd(ladder['D']![1]).$1, parseMeanSd(ladder['A0']![1]).$1);
      expect(eval.twoViewVersusAverage, want);
      final sentence = S.methodModelSentence(LadderModel.d, eval);
      expect(
        sentence,
        contains(switch (want) {
          VersusAverage.better => 'Lower average error',
          VersusAverage.equal => 'No lower average error',
          VersusAverage.worse => 'Higher average error',
        }),
      );
    });

    test('bias-corrected checklist (A′) vs the training average, from the README rows', () {
      final ladder = ladderOf(eval.modelsSource);
      final want = versus(parseMeanSd(ladder['A′']![1]).$1, parseMeanSd(ladder['A0']![1]).$1);
      expect(eval.aPrimeVersusAverage, want);
      expect(
        S.methodModelSentence(LadderModel.aPrime, eval),
        contains(switch (want) {
          VersusAverage.better => 'Lower average error',
          VersusAverage.equal => 'No lower average error',
          VersusAverage.worse => 'higher average error',
        }),
      );
    });

    test('numbers measured on different delegates are labelled as such', () {
      final line = S.methodModelLimits(eval).singleWhere((l) => l.contains('permutation test'));
      expect(line, contains('on ${eval.defaultDelegate.wire} landmarks'));
      expect(line, contains('measured on ${eval.significance.measuredOn.wire} landmarks'));
    });

    test('single view: the stated comparison is the one the README numbers give', () {
      final rows = {for (final r in table(readme(eval.singleViewSource), '### Single view')) r[0]: r};
      final want = versus(parseMeanSd(rows['D']![1]).$1, parseMeanSd(rows['A0']![1]).$1);
      expect(eval.singleViewVersusAverage, want);
      final phrase = S.versusAverage(want);
      expect(S.stateChecklistOnlyBody(eval), contains(phrase));
      expect(S.methodModelLimits(eval).where((l) => l.contains(phrase)), hasLength(1));
      // D-018: single view shows the checklist only. A product rule, not a result.
      expect(eval.singleViewEstimateShown, isFalse);
    });

    test('estimates at or above the cut-off: the text states the count', () {
      final n = eval.modelTrialsAtOrAboveCutoff;
      expect(
        S.methodModelLimits(eval).where((l) => l.contains('estimated ${n == 0 ? 'no' : '$n'} test jump')),
        hasLength(1),
      );
    });

    test('significance: the text gives p, says whether it is significant, and where it was measured', () {
      final sig = eval.significance;
      final line = S.methodModelLimits(eval).singleWhere((l) => l.contains('permutation test'));
      expect(line, contains('p = ${sig.pValue.toStringAsFixed(3)}'));
      expect(line, contains(sig.pValue < 0.05 ? 'held' : 'not significantly'));
      expect(line, contains('measured on ${sig.measuredOn.wire} landmarks'));
    });

    test('"Tested on": the two-view rows the ladder was evaluated on, not the labelled set', () {
      final intro = S.methodPerformanceIntro(eval);
      expect(intro, contains('${eval.modelsRows} two-view jumps from ${eval.subjects} adults'));
      expect(intro, isNot(contains('lab-scored')));
    });

    test(
      'default delegate vs training delegate: the text states the same-row numbers and their direction',
      () {
        final lines = S.methodModelLimits(eval).where((l) => l.startsWith('Agreement on'));
        final cpuIcc = eval.cpuOnSameRowsIccD;
        if (cpuIcc == null) {
          expect(lines, isEmpty, reason: 'the default is the training delegate: nothing to compare');
          return;
        }
        final line = lines.single;
        final d = eval.models[LadderModel.d]!;
        expect(line, contains('ICC ${d.iccMean.toStringAsFixed(2)} against ${cpuIcc.toStringAsFixed(2)}'));
        expect(line, contains(d.iccMean < cpuIcc ? 'is lower' : 'is not lower'));
        expect(line, contains('same ${eval.modelsRows} jumps'));
      },
    );

    test(
      'significance: the training-delegate numbers it was measured with, and "near the threshold" only near it',
      () {
        final sig = eval.significance;
        final line = S.methodModelLimits(eval).singleWhere((l) => l.contains('permutation test'));
        expect(
          line,
          contains(
            '${sig.maeD.toStringAsFixed(2)} against ${sig.maeA0.toStringAsFixed(2)} over ${sig.rows} jumps',
          ),
        );
        expect(line.contains('near the 0.05 threshold'), sig.pValue >= 0.025 && sig.pValue < 0.1);
      },
    );

    test('the model name comes from the JSON version', () {
      expect(S.methodPerformanceTitle(eval), contains(eval.displayName));
      expect(S.methodModelName(LadderModel.d, eval).toLowerCase(), startsWith(eval.displayName));
    });
  });

  test('the evaluated cut-off is the LESS rule file cut-off', () {
    expect(eval.cutoff, lessThreshold);
  });

  group('the loader', () {
    Map<String, Object?> json() =>
        jsonDecode(File('assets/shared/model_v1_eval.json').readAsStringSync()) as Map<String, Object?>;
    Map<String, Object?> block(Map<String, Object?> j, String d) =>
        (j['delegates']! as Map<String, Object?>)[d]! as Map<String, Object?>;

    test('rejects limits in the other sign convention', () {
      final j = json();
      (block(j, 'cpu')['limitsOfAgreement']! as Map<String, Object?>)['difference'] = 'reference - estimate';
      expect(() => ModelEval.fromJson(j), throwsA(isA<ModelEvalFormatException>()));
    });

    test('rejects a missing delegate block', () {
      final j = json();
      (j['delegates']! as Map<String, Object?>).remove('gpu');
      expect(() => ModelEval.fromJson(j), throwsA(isA<ModelEvalFormatException>()));
    });

    test('reads older assets without a review cue and rejects a mismatched sample count', () {
      expect(ModelEval.fromJson(json()..remove('checklistReview')).twoViewCpuReviewBias, isNull);
      final j = json();
      (j['checklistReview']! as Map<String, Object?>)['trials'] = 0;
      expect(() => ModelEval.fromJson(j), throwsA(isA<ModelEvalFormatException>()));
    });

    test('rejects an unknown default delegate', () {
      expect(
        () => ModelEval.fromJson(json()..['default'] = 'webgpu'),
        throwsA(isA<ModelEvalFormatException>()),
      );
    });

    test('rejects a block without its source SHA', () {
      final j = json();
      ((j['singleView']! as Map<String, Object?>)['source']! as Map<String, Object?>).remove('readme_sha256');
      expect(() => ModelEval.fromJson(j), throwsA(isA<ModelEvalFormatException>()));
    });
  });
}
