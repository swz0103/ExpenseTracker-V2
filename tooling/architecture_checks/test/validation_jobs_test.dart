import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The validation's Flutter packages run in jobs side by side behind the
/// one name the branch rules require, `flutter-host` (docs/release.md,
/// 分支保護), the app's suite in shares; and the work the review found done
/// twice stays done once.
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
    expect(flutterJobs, hasLength(greaterThan(1)));
    expect((host['needs'] as YamlList).toSet(), flutterJobs.toSet());
    // Without always() it would be skipped when one it needs fails, and a
    // skipped job counts as passed for the branch rules.
    expect(host['if'], 'always()');
    final step = (host['steps'] as YamlList).single as YamlMap;
    expect(step['env'], {'NEEDS': r'${{ toJSON(needs) }}'});

    // The step itself, with what GitHub would hand it.
    int gate(Map<String, String> results) => Process.runSync(
      'bash',
      ['-e', '-c', step['run'] as String],
      environment: {
        'NEEDS': jsonEncode({
          for (final MapEntry(key: job, value: result) in results.entries)
            job: {'result': result, 'outputs': <String, String>{}},
        }),
      },
    ).exitCode;
    final passed = {for (final job in flutterJobs) job: 'success'};
    expect(gate(passed), 0);
    for (final job in flutterJobs) {
      for (final result in ['failure', 'cancelled', 'skipped', '']) {
        expect(gate({...passed, job: result}), 1, reason: '$job: $result');
      }
    }
    expect(gate({}), 1);
  });

  test('the shares of the app\'s suite are all of it, each in one job', () {
    final tests = jobs['flutter-app-tests'] as YamlMap;
    final strategy = tests['strategy'] as YamlMap;
    final shards = ((strategy['matrix'] as YamlMap)['shard'] as YamlList)
        .cast<int>();
    expect(shards, [for (var i = 1; i <= shards.length; i++) i]);
    expect(
      runs('flutter-app-tests'),
      contains('-Shard \${{ matrix.shard }}/${shards.length}'),
    );
    // Judged once every share's coverage is in one report.
    final judge = jobs['flutter-app-coverage'] as YamlMap;
    expect(judge['needs'], 'flutter-app-tests');
    expect(judge.containsKey('if'), isFalse);
    final text = runs('flutter-app-coverage');
    expect(
      RegExp(r'app-coverage-(\d+)/lcov\.info')
          .allMatches(text)
          .map((m) => int.parse(m[1]!)),
      shards,
    );
    expect(
      text.indexOf('after_app_tests.dart'),
      greaterThan(text.indexOf('merge_coverage.dart')),
    );

    // The host checks hand every test file to one share and no other.
    List<String> share(int shard) {
      final plan = Process.runSync('pwsh', [
        '-NoProfile',
        '-File',
        p.join(root, 'tooling', 'run-host-checks.ps1'),
        ...['-Package', 'apps/expense_tracker', '-Part', 'tests'],
        ...['-Shard', '$shard/${shards.length}', '-PlanOnly'],
      ]);
      expect(plan.exitCode, 0, reason: '${plan.stderr}');
      return [
        for (final line in const LineSplitter().convert('${plan.stdout}'))
          if (line.startsWith('test/')) line,
      ];
    }

    final app = p.join(root, 'apps', 'expense_tracker');
    final shared = [for (final shard in shards) ...share(shard)];
    expect(
      shared..sort(),
      [
        for (final file in Directory(
          p.join(app, 'test'),
        ).listSync(recursive: true))
          if (file is File && file.path.endsWith('_test.dart'))
            p.posix.joinAll(p.split(p.relative(file.path, from: app))),
      ]..sort(),
    );
  }, skip: _pwsh ? false : 'PowerShell is not installed; CI runs this');

  test('each package is checked in one job, the app\'s three parts in one '
      'each, and its coverage floor read where its lcov.info is', () {
    final checkedIn = <String, String>{};
    final parts = <String>{};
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
      // The app is asked for by part, each part in one job.
      const app = 'apps/expense_tracker';
      if (packages.contains(app)) {
        final part = RegExp(r'-Part (\w+)').allMatches(text).single[1]!;
        expect(parts.add(part), isTrue, reason: '$part: twice, now in $job');
        packages.remove(app);
      }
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
        // The app's, from the shares' reports made one.
        job == 'flutter-app-coverage' ? {app} : isEmpty,
        reason: '$job checks a floor of a package it does not test',
      );
    }
    expect(parts, {'checks', 'tests', 'gates'});
  });

  test('nothing the full suite runs is run on its own before it', () {
    final app = runs('flutter-app');
    expect(app, contains('--none-open'));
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

/// Whether the host checks can be asked for their plan here. CI's runners
/// have PowerShell, and there it is not left out.
final _pwsh =
    Platform.environment['CI'] != null ||
    (Platform.environment['PATH'] ?? '')
        .split(Platform.isWindows ? ';' : ':')
        .any(
          (dir) => [
            'pwsh',
            'pwsh.exe',
          ].any((name) => File(p.join(dir, name)).existsSync()),
        );
