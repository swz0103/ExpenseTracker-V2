import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The validation's Flutter packages run in two jobs side by side
/// (review 158 R158-3) behind the one name the branch rules require,
/// `flutter-host` (docs/android.md, 分支保護); and the work the review
/// found done twice stays done once (R158-2, R158-4).
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  final workflow = loadYaml(
    File(p.join(root, '.github', 'workflows', 'integration-validation.yml'))
        .readAsStringSync(),
  ) as YamlMap;
  final jobs = workflow['jobs'] as YamlMap;
  String runs(String job) => [
    for (final step in (jobs[job] as YamlMap)['steps'] as YamlList)
      '${(step as YamlMap)['run'] ?? ''}',
  ].join('\n');

  test('the required checks keep their names', () {
    expect(jobs.keys, containsAll(['dart', 'flutter-host']));
  });

  test('flutter-host passes only when every Flutter job did', () {
    final host = jobs['flutter-host'] as YamlMap;
    final flutterJobs = [
      for (final name in jobs.keys)
        if ('$name'.startsWith('flutter-') && name != 'flutter-host') '$name',
    ];
    expect(flutterJobs, ['flutter-modules', 'flutter-app']);
    expect((host['needs'] as YamlList).toList(), flutterJobs);
    // Without always() it would be skipped when one it needs fails, and a
    // skipped job counts as passed for the branch rules.
    expect(host['if'], 'always()');
    final check = runs('flutter-host');
    for (final job in flutterJobs) {
      final variable = (host['steps'] as YamlList)
          .cast<YamlMap>()
          .map((s) => s['env'] as YamlMap?)
          .whereType<YamlMap>()
          .expand((env) => env.entries)
          .firstWhere((e) => '${e.value}' == '\${{ needs.$job.result }}')
          .key;
      expect(check, contains('"\$$variable" != success'));
    }
    expect(check, contains('exit 1'));
  });

  test('each package is checked in one job, and its coverage floor read '
      'there, where its lcov.info is', () {
    final checkedIn = <String, String>{};
    for (final MapEntry(key: job, value: _) in jobs.entries) {
      final text = runs('$job');
      final packages = <String>{
        ...RegExp(r'-Package (\S+)').allMatches(text).map((m) => m[1]!),
        for (final m in RegExp(
          r"^\s+'((?:apps|packages|modules|infrastructure|tooling)/[a-z_/]+)'",
          multiLine: true,
        ).allMatches(text))
          m[1]!,
      };
      for (final package in packages) {
        expect(
          checkedIn[package],
          isNull,
          reason: '$package is checked in ${checkedIn[package]} and $job',
        );
        checkedIn[package] = '$job';
      }
      final floors =
          RegExp(
                r'bin/(?:check_coverage|after_app_tests)\.dart'
                r'((?:\s+\\?\s*[a-z_]+/[a-z_/]+)+)',
              )
              .allMatches(text)
              .expand((m) => m[1]!.split(RegExp(r'[\s\\]+')))
              .where((s) => s.isNotEmpty)
              .toSet();
      final floorsFile = File(p.join(root, 'tooling', 'coverage_floors.json'))
          .readAsStringSync();
      for (final package in packages) {
        if (!floorsFile.contains('"$package"')) continue;
        expect(
          floors,
          contains(package),
          reason: '$job writes $package coverage but does not check its floor',
        );
      }
      expect(
        floors.difference(packages),
        isEmpty,
        reason: '$job checks a floor of a package it does not test',
      );
    }
  });

  test('nothing the full suite runs is run on its own before it', () {
    final app = runs('flutter-app');
    expect(app, isNot(contains('test/baseline')));
    // The suite with RUN_KNOWN_DEFECTS only after --none-open said one is
    // open.
    final open = app.indexOf('--none-open');
    expect(open, isNot(-1));
    expect(app.indexOf('RUN_KNOWN_DEFECTS=true'), greaterThan(open));
    // tooling/rules' own tests check the repository (test/repo_test.dart).
    expect(runs('dart'), isNot(contains('tooling/rules/bin/check.dart')));
  });
}
