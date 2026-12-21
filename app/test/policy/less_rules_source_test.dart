import 'dart:convert';
import 'dart:io';

import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:acl_screening/pipeline/config.dart';
import 'package:acl_screening/pipeline/labels/kinematics.dart';
import 'package:acl_screening/pipeline/labels/less_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// shared/less_rules.json is the only place a LESS threshold, band, cut-off
/// or tag may be written down. These tests fail if one is hard-coded in Dart.
void main() {
  final shared = File('../shared/less_rules.json');
  Map<String, Object?> fresh() => jsonDecode(shared.readAsStringSync()) as Map<String, Object?>;

  tearDown(() => LessRules.install(LessRules.fromJson(fresh())));

  test('the bundled assets match the authoritative shared files in checkouts and extracted ZIPs', () {
    final assets = Directory('assets/shared');
    if (FileSystemEntity.isLinkSync(assets.path)) {
      expect(assets.resolveSymbolicLinksSync(), Directory('../shared').resolveSymbolicLinksSync());
    }
    for (final file in Directory('../shared').listSync().whereType<File>()) {
      final name = file.uri.pathSegments.last;
      expect(File('${assets.path}/$name').readAsBytesSync(), file.readAsBytesSync(), reason: name);
    }
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/shared/less_rules.json'));
  });

  test('every threshold in the file changes the rule the app shows', () {
    final base = {for (final i in LessItem.values) i: S.lessRule(i)};
    for (final item in LessItem.values) {
      for (final key in LessRules.expectedKeys[item]!) {
        final json = fresh();
        final all = (json['items']! as List).cast<Map<String, Object?>>();
        // Items 5 and 15 must share their tolerance, so they move together.
        final shared = key == 'medialToleranceHipWidths';
        for (final entry in shared ? [all[4], all[14]] : [all[item.index]]) {
          final t = (entry['thresholds']! as Map<String, Object?>)[key]! as Map<String, Object?>;
          t['value'] = (t['value']! as num) + 3;
        }
        LessRules.install(LessRules.fromJson(json));
        expect(S.lessRule(item), isNot(base[item]), reason: '${item.name}.$key is not read from the file');
      }
    }
  });

  test('item 17\'s rule parameters come from the file', () {
    final base = S.lessRule(LessItem.overallImpression);
    final json = fresh();
    final rule = (json['items']! as List).cast<Map<String, Object?>>()[16]['rule']! as Map<String, Object?>;
    rule['frontalTransverseItems'] = [5, 6, 15];
    LessRules.install(LessRules.fromJson(json));
    expect(S.lessRule(LessItem.overallImpression), isNot(base));
    expect(LessRules.current.overallImpression.frontalTransverseItems, [
      LessItem.medialKneePositionIc,
      LessItem.lateralTrunkFlexionIc,
      LessItem.medialKneeDisplacement,
    ]);
  });

  test('the cut-off, its citation and the sensitivity cut-offs come from the file', () {
    final json = fresh();
    (json['cutoff']! as Map<String, Object?>)['value'] = 9;
    json['sensitivityCutoffs'] = [8, 10];
    LessRules.install(LessRules.fromJson(json));
    expect(lessThreshold, 9);
    expect(lessScoreIsFlagged(9), isTrue);
    expect(lessScoreIsFlagged(8), isFalse);
    expect(S.stateBelow, contains('(9)'));
    expect(S.stateAbove, contains('(9)'));
    expect(S.lessCutoffCitation, contains('≥ 9'));
    expect(lessSensitivityThresholds, [8, 10]);
  });

  test('scoring reads the file: moving a threshold moves the decision (the port, D-039)', () {
    Sided both(double v) => {'L': v, 'R': v};
    const none = <String, double?>{'L': null, 'R': null};
    final k = LandingKinematics(
      view: 'two_view',
      icTimeS: both(0.5),
      kfmaxTimeS: both(0.8),
      kneeFlexionIc: both(32),
      kneeFlexionKfmax: none,
      hipFlexionIc: none,
      hipFlexionKfmax: none,
      trunkFlexionIc: null,
      trunkFlexionKfmax: null,
      footAngleIc: none,
      kneeMedialOffsetIc: none,
      kneeMedialOffsetMax: none,
      trunkLateralIc: null,
      stanceWidthIc: null,
      footProgressionIc: none,
      footProgressionMax: none,
      footProgressionMin: none,
    );
    expect(LessRulesPort(LessConfig.fromJson(fresh())).score(k)[1], 0);
    final json = fresh();
    final item1 = (json['items']! as List).cast<Map<String, Object?>>().first;
    ((item1['thresholds']! as Map<String, Object?>)['minDeg']! as Map<String, Object?>)['value'] = 35;
    expect(LessRulesPort(LessConfig.fromJson(json)).score(k)[1], 1);
  });

  test('no Dart file writes a LESS value down', () {
    final dart = Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    final patterns = <RegExp>[
      // A rule threshold built from a literal.
      RegExp(r'RuleThreshold\(\s*-?\d'),
      // The cut-off or its alternatives as literals.
      RegExp(r'lessThreshold\s*=\s*\d|lessSensitivityThresholds\s*=\s*(const\s*)?\['),
      RegExp(r'less-rules \d'),
    ];
    // The rule code compares features with thresholds; a numeric literal in
    // one of those comparisons (other than 0) would be a hard-coded value.
    final ruleFiles = dart.where((f) => f.path.endsWith('less.dart') || f.path.endsWith('less_rules.dart'));
    final literalComparison = RegExp(r'[<>]=?\s*-?(?:[1-9]\d*(?:\.\d+)?|0\.\d+)\b');
    final hits = <String>[
      for (final f in dart)
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (patterns.any((p) => p.hasMatch(line))) '${f.path}:${i + 1}: ${line.trim()}',
      for (final f in ruleFiles)
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (!line.trimLeft().startsWith('//') && literalComparison.hasMatch(line))
            '${f.path}:${i + 1}: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: 'LESS value outside shared/less_rules.json:\n${hits.join('\n')}');
  });

  group('the parser refuses a rule file it cannot trust', () {
    Map<String, Object?> item(Map<String, Object?> json, int number) =>
        (json['items']! as List).cast<Map<String, Object?>>()[number - 1];

    void expectRejected(void Function(Map<String, Object?> json) edit) {
      final json = fresh();
      edit(json);
      expect(() => LessRules.fromJson(json), throwsA(isA<LessRulesFormatException>()));
    }

    test('a missing threshold', () => expectRejected((j) => (item(j, 1)['thresholds']! as Map).clear()));
    test('an unknown threshold name', () {
      expectRejected(
        (j) => (item(j, 2)['thresholds']! as Map)['minDegrees'] = {'value': 1, 'source': 'provisional'},
      );
    });
    test('items out of published order', () {
      expectRejected((j) {
        final items = j['items']! as List;
        final nine = items[8];
        items[8] = items[9];
        items[9] = nine;
      });
    });
    test('a published value without a citation', () {
      expectRejected((j) => ((item(j, 1)['thresholds']! as Map)['minDeg']! as Map).remove('citation'));
    });
    test(
      'an item tagged published that uses a provisional value',
      () => expectRejected((j) => item(j, 2)['tag'] = 'published'),
    );
    test('items 5 and 15 with different tolerances', () {
      expectRejected((j) {
        final t = (item(j, 15)['thresholds']! as Map)['medialToleranceHipWidths']! as Map;
        t['value'] = (t['value']! as num) + 0.05;
      });
    });
    test('item 17 without its rule', () => expectRejected((j) => item(j, 17).remove('rule')));
    test('an unknown length normaliser', () {
      expectRejected((j) => (j['lengthNormaliser']! as Map)['value'] = 'thighLength');
    });
    test('a cut-off compared with anything but >=', () {
      expectRejected((j) => (j['cutoff']! as Map)['comparison'] = '>');
    });
  });
}
