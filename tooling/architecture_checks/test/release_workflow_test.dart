import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The release workflow (android.yml) and what the docs say of it.
///
/// - The versionCode is a fixed base plus the run number,
///   never the bare run number (which restarts when the workflow is
///   renamed or recreated), and main refuses a build not above the
///   latest release's.
/// - For rolling back, every release of the last 30 days is kept and never
///   fewer than the newest five, and the documents that describe it say
///   the same.
/// - The release scripts (.github/scripts) are run against a fake `gh`.
/// - Every action is pinned to a full commit SHA.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  String read(String path) => File(p.join(root, path)).readAsStringSync();
  final source = read('.github/workflows/android.yml');
  final workflow = loadYaml(source) as YamlMap;
  YamlMap job(String name) => (workflow['jobs'] as YamlMap)[name] as YamlMap;
  List<YamlMap> steps(String name) => [
    for (final step in job(name)['steps'] as YamlList) step as YamlMap,
  ];
  YamlMap step(String jobName, String stepName) =>
      steps(jobName).singleWhere((s) => s['name'] == stepName);

  /// 0.22.0's build, the last published with the bare run number.
  const published = 478;

  test('the build number is a base above the published one plus the run '
      'number, everywhere it is used', () {
    final base = (workflow['env'] as YamlMap)['BUILD_BASE'];
    expect(base, isA<int>());
    expect(base as int, greaterThan(published));
    // The bare run number is no longer any build's number.
    expect(source, isNot(contains(r'${{ github.run_number }}')));
    final build = step('build', 'Build the APK')['run'] as String;
    expect(build, contains(r'--build-number="$BUILD"'));
    expect(build, contains(r'--dart-define=APP_BUILD="$BUILD"'));
    expect(build, contains(r'echo "$BUILD" > "$RUNNER_TEMP/build.txt"'));
    final play = step('play', 'Build the App Bundle')['run'] as String;
    // The bundle tells the app its build as the APK does:
    // without it, the build is 0.
    expect(play, contains(r'build=$((BUILD_BASE + GITHUB_RUN_NUMBER))'));
    expect(play, contains(r'--build-number="$build"'));
    expect(play, contains(r'--dart-define=APP_BUILD="$build"'));
    expect(play, contains(r'--dart-define=APP_VERSION="$version"'));
    final sign = step('sign', 'Sign with the release key')['run'] as String;
    expect(sign, contains(r'build="$(cat "$RUNNER_TEMP/apk/build.txt")"'));
    expect(sign, contains(r'--argjson build "$build"'));
  });

  test('a release keeps the names of the failures the error log tells by '
      'type, and what R8 renamed the other classes to', () {
    final rules = read('apps/expense_tracker/android/app/proguard-rules.pro');
    expect(
      rules.split('\n'),
      contains('-keepnames class * extends java.lang.Throwable'),
    );
    final run = step('build', 'Build the APK')['run'] as String;
    expect(
      run,
      contains(
        'mapping=build/app/outputs/mapping/sideloadRelease/mapping.txt\n'
        r'cp "$mapping" "$RUNNER_TEMP/symbols/"',
      ),
    );
    // The build itself is asked too: the rule could stop holding with a
    // newer R8.
    final asked = RegExp(
      r"failure='io\.github\.swz0103\.expensetracker\.(\w+)\$(\w+)'",
    ).firstMatch(run)!;
    expect(
      read(
        'apps/expense_tracker/android/app/src/main/kotlin/io/github/swz0103/'
        'expensetracker/${asked[1]}.kt',
      ),
      contains('class ${asked[2]} : IOException('),
    );
    final kept = step('build', 'Keep the debug symbols')['with'] as YamlMap;
    expect(kept['path'], r'${{ runner.temp }}/symbols');
  });

  test('the test app, with its made-up book, is opened on the '
      'emulator and kept apart from what is signed and published', () {
    final run = step('build', 'Build the test app')['run'] as String;
    expect(run, contains('flutter build apk --profile '));
    expect(run, contains('--target lib/main_dev.dart'));
    expect('main_dev.dart'.allMatches(source), hasLength(2));
    final kept = step('build', 'Keep the test app')['with'] as YamlMap;
    expect(kept['name'], 'test-app');
    final handed = step('build', 'Hand the APK to the sign job')['with'];
    expect((handed as YamlMap)['path'], isNot(contains('test.apk')));
    expect(
      (step('build', 'Open the APKs on an emulator')['with']
          as YamlMap)['script'],
      contains(
        r'"$RUNNER_TEMP/ExpenseTracker-test.apk" '
        'io.github.swz0103.expensetracker.dev',
      ),
    );
  });

  test('main refuses a build number not above the latest release\'s, '
      'before building, with the script the tests below run', () {
    final names = [for (final s in steps('build')) s['name']];
    const check = "The build number is above the latest release's";
    expect(names, contains(check));
    expect(names.indexOf(check), lessThan(names.indexOf('Build the APK')));
    final run = step('build', check)['run'] as String;
    expect(run, contains(r'build=$((BUILD_BASE + GITHUB_RUN_NUMBER))'));
    expect(
      run,
      contains(r'bash .github/scripts/build-number-check.sh "$build"'),
    );
    expect(
      (step('build', check)['env'] as YamlMap)['MAIN'],
      r"${{ github.event_name == 'workflow_run' }}",
    );
  });

  test('a change to the release scripts runs the '
      'validation that runs their tests, and the Android build', () {
    List<String> paths(String file, String event) {
      final on = (loadYaml(read('.github/workflows/$file')) as YamlMap)['on'];
      return ((on as YamlMap)[event] as YamlMap)['paths']
          .cast<String>()
          .toList();
    }

    // On a pull request the validation always runs (workflow_paths_test).
    expect(
      paths('integration-validation.yml', 'push'),
      contains('.github/scripts/**'),
    );
    expect(
      paths('android.yml', 'pull_request'),
      contains('.github/scripts/**'),
    );
  });

  test('publish marks the latest and keeps releases with the scripts the '
      'tests below run, checked out alone and without credentials', () {
    final checkout = steps('publish')
        .singleWhere((s) => '${s['uses']}'.startsWith('actions/checkout@'));
    final w = checkout['with'] as YamlMap;
    expect(w['sparse-checkout'], '.github/scripts');
    expect(w['path'], 'scripts');
    expect(w['persist-credentials'], isFalse);
    expect(w['ref'], r'${{ github.event.workflow_run.head_sha }}');
    final run =
        step('publish', "Publish the version's release")['run'] as String;
    expect(
      run,
      contains(
        r'bash scripts/.github/scripts/release-mark.sh "$build" "$tag" '
        r'"$RUNNER_TEMP/mark"',
      ),
    );
    expect(run, contains(r'"$mark"'));
  });

  test('the releases of the last 30 days are kept, at least five, their '
      'tags never deleted', () {
    final keep = steps('publish').last;
    expect(keep['name'], 'Keep the releases to roll back to');
    expect((keep['env'] as YamlMap)['KEEP'], 5);
    expect((keep['env'] as YamlMap)['KEEP_DAYS'], 30);
    expect(keep['run'], 'bash scripts/.github/scripts/keep-releases.sh');
    final script = read('.github/scripts/keep-releases.sh');
    expect(script, contains('gh release delete'));
    expect(script, isNot(contains('--cleanup-tag')));
    expect(script, isNot(contains('git/refs/tags')));
    // Nothing else deletes a release or a tag.
    final everything = [
      source,
      for (final file in Directory(
        p.join(root, '.github', 'scripts'),
      ).listSync().whereType<File>())
        file.readAsStringSync(),
    ].join('\n');
    expect(
      RegExp(r'gh release delete|-X DELETE').allMatches(everything),
      hasLength(1),
    );
  });

  group('the release scripts, run against a fake gh', () {
    late Directory temp;
    late Directory fake;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('release-scripts-');
      fake = Directory(p.join(temp.path, 'fake'))..createSync();
      Directory(p.join(temp.path, 'bin')).createSync();
      Directory(p.join(temp.path, 'runner')).createSync();
      final gh = File(p.join(temp.path, 'bin', 'gh'))
        ..writeAsStringSync(_fakeGh);
      Process.runSync('chmod', ['+x', gh.path]);
    });
    tearDown(() => temp.deleteSync(recursive: true));

    /// The latest release is [tag], with update.json naming [build]
    /// ([updateJson] false: no update.json on it; [build] null: one that
    /// names none). Not called: GitHub answers 404 (no release yet).
    void latest(String tag, {Object? build, bool updateJson = true}) {
      File(p.join(fake.path, 'latest.json')).writeAsStringSync(
        jsonEncode({
          'tag_name': tag,
          'assets': [
            if (updateJson) {'name': 'update.json'},
            {'name': 'ExpenseTracker.apk'},
          ],
        }),
      );
      final file = File(p.join(fake.path, 'assets', tag, 'update.json'));
      if (file.existsSync()) file.deleteSync();
      if (!updateJson) return;
      file
        ..createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({'version': tag.substring(1), 'build': ?build}),
        );
    }

    /// GitHub fails to answer for the latest release.
    void latestFails() =>
        File(p.join(fake.path, 'latest.fail'))
            .writeAsStringSync('gh: Server Error (HTTP 500)');

    /// [tags], each with whether it is a draft, published as long ago as
    /// [age] says: a year where it says nothing.
    void releases(
      List<(String, bool)> tags, {
      Map<String, Duration> age = const {},
    }) => File(p.join(fake.path, 'releases.json')).writeAsStringSync(
      jsonEncode([
        for (final (tag, draft) in tags)
          {
            'tag_name': tag,
            'draft': draft,
            // As GitHub writes it: whole seconds, UTC.
            'published_at': draft
                ? null
                : '${DateTime.now().toUtc().subtract(age[tag] ?? const Duration(days: 365)).toIso8601String().split('.').first}Z',
          },
      ]),
    );

    /// The releases kept besides the latest, each with an update.json
    /// naming its build ([builds]' value; null: one that names none), and
    /// [latestTag] in the list as GitHub lists it.
    void kept(String latestTag, Map<String, Object?> builds) {
      File(p.join(fake.path, 'releases.json')).writeAsStringSync(
        jsonEncode([
          {
            'tag_name': latestTag,
            'draft': false,
            'assets': [
              {'name': 'notes.txt'},
            ],
          },
          for (final tag in builds.keys)
            {
              'tag_name': tag,
              'draft': false,
              'assets': [
                {'name': 'update.json'},
              ],
            },
        ]),
      );
      for (final MapEntry(key: tag, value: build) in builds.entries) {
        File(p.join(fake.path, 'assets', tag, 'update.json'))
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode({'version': tag.substring(1), 'build': ?build}),
          );
      }
    }

    List<String> calls() {
      final file = File(p.join(fake.path, 'calls'));
      return file.existsSync() ? file.readAsLinesSync() : const [];
    }

    List<String> deleted() => [
      for (final call in calls())
        if (call.startsWith('release delete ')) call.split(' ')[2],
    ];

    ProcessResult run(String script, List<String> args, {bool main = true}) =>
        Process.runSync(
          'bash',
          [p.join(root, '.github', 'scripts', script), ...args],
          environment: {
            'PATH':
                '${p.join(temp.path, 'bin')}:${Platform.environment['PATH']}',
            'FAKE': fake.path,
            'GITHUB_REPOSITORY': 'owner/repo',
            'RUNNER_TEMP': p.join(temp.path, 'runner'),
            'MAIN': '$main',
            'BUILD_BASE': '10000',
            'GITHUB_RUN_NUMBER': '650',
            'KEEP': '5',
            'KEEP_DAYS': '30',
          },
        );

    ProcessResult check(int build, {bool main = true}) =>
        run('build-number-check.sh', ['$build'], main: main);

    /// What release-mark.sh decides for [build]: the flag, or null when
    /// it failed.
    String? mark(int build) {
      final out = p.join(temp.path, 'mark');
      final result = run('release-mark.sh', ['$build', 'v1.0.0', out]);
      if (result.exitCode != 0) return null;
      return File(out).readAsStringSync().trim();
    }

    group('the build number check', () {
      test('passes a build above the latest release\'s', () {
        latest('v0.22.0', build: 478);
        final result = check(10650);
        expect(result.exitCode, 0, reason: '${result.stdout}');
        expect(result.stdout, contains('Build 10650 is above v0.22.0'));
      });

      test('fails main on a build not above it, equal or below', () {
        latest('v0.22.0', build: 10650);
        for (final build in [10650, 10649, 650]) {
          final result = check(build);
          expect(result.exitCode, 1, reason: '$build');
          expect(result.stdout, contains('::error::'));
          expect(result.stdout, contains('raise BUILD_BASE'));
        }
      });

      test('only warns on a pull request or a manual run', () {
        latest('v0.22.0', build: 10650);
        final result = check(650, main: false);
        expect(result.exitCode, 0);
        expect(result.stdout, contains('::warning::'));
      });

      test('passes any build with no release yet (404)', () {
        final result = check(1);
        expect(result.exitCode, 0);
        expect(result.stdout, contains('No release yet'));
      });

      test('fails main when the latest cannot be read; a PR only warns', () {
        latestFails();
        expect(check(10650).exitCode, 1);
        final pr = check(10650, main: false);
        expect(pr.exitCode, 0);
        expect(pr.stdout, contains('::warning::'));
      });
    });

    group('marking the latest', () {
      test('marks a newer build the latest, never an older one', () {
        latest('v0.22.0', build: 10650);
        expect(mark(10651), '--latest');
        expect(mark(10650), '--latest=false');
        expect(mark(478), '--latest=false');
      });

      test('marks the first release the latest (404)', () {
        expect(mark(10650), '--latest');
      });

      test('fails when the latest cannot be read', () {
        latestFails();
        expect(mark(10650), isNull);
      });
    });

    group('a latest release with no build is compared '
        'with the highest build of the other releases kept', () {
      test('no update.json, or one naming no build: a build below a kept '
          "release's fails main and is not marked the latest", () {
        for (final (updateJson, label) in [
          (false, 'no update.json'),
          (true, 'no build in it'),
        ]) {
          latest('v0.30.0', updateJson: updateJson);
          kept('v0.30.0', {'v0.29.0': 10700, 'v0.28.0': 10650});
          final result = check(10001);
          expect(result.exitCode, 1, reason: label);
          expect(result.stdout, contains('::error::'), reason: label);
          expect(result.stdout, contains("v0.29.0's build 10700"));
          expect(mark(10001), '--latest=false', reason: label);
          expect(mark(10700), '--latest=false', reason: label);
          // Above every build kept: published and marked the latest.
          final above = check(10701);
          expect(above.exitCode, 0, reason: label);
          expect(above.stdout, contains('::warning::'));
          expect(mark(10701), '--latest', reason: label);
        }
      });

      test('a pull request only warns', () {
        latest('v0.30.0', updateJson: false);
        kept('v0.30.0', {'v0.29.0': 10700});
        final result = check(10001, main: false);
        expect(result.exitCode, 0);
        expect(result.stdout, contains('::warning::'));
      });

      test('with no release kept naming a build, main fails, a pull request '
          'warns, and nothing is marked the latest', () {
        latest('v0.30.0', updateJson: false);
        kept('v0.30.0', {'v0.29.0': null});
        final result = check(10001);
        expect(result.exitCode, 1);
        expect(result.stdout, contains('::error::'));
        expect(result.stdout, contains('not known'));
        final pr = check(10001, main: false);
        expect(pr.exitCode, 0);
        expect(pr.stdout, contains('::warning::'));
        expect(mark(10001), isNull);
        expect(mark(99999), isNull);
      });

      test('the list failing to be read fails like the latest failing', () {
        latest('v0.30.0', updateJson: false);
        File(p.join(fake.path, 'releases.fail'))
            .writeAsStringSync('gh: Server Error (HTTP 500)');
        final result = check(10001);
        expect(result.exitCode, 1);
        expect(result.stdout, contains('could not be read'));
        expect(result.stderr, contains('HTTP 500'));
        expect(mark(10001), isNull);
      });
    });

    group('the highest build of the latest and every '
        'other release kept, even when the latest names one', () {
      test('rolled back to v0.30.0 (10700) with v0.31.0 (10750) kept: '
          '10710 fails main, naming v0.31.0, and is not marked the '
          'latest', () {
        latest('v0.30.0', build: 10700);
        kept('v0.30.0', {'v0.31.0': 10750, 'v0.29.0': 10650});
        final result = check(10710);
        expect(result.exitCode, 1, reason: '${result.stdout}');
        expect(result.stdout, contains('::error::'));
        // The number to raise BUILD_BASE above, not the latest's.
        expect(result.stdout, contains("v0.31.0's build 10750"));
        expect(result.stdout, contains('raise BUILD_BASE'));
        expect(mark(10710), '--latest=false');
        expect(mark(10750), '--latest=false');
        final above = check(10751);
        expect(above.exitCode, 0, reason: '${above.stdout}');
        expect(above.stdout, contains("v0.31.0's build 10750"));
        expect(mark(10751), '--latest');
      });

      test('the latest the highest: compared with it, as before', () {
        latest('v0.31.0', build: 10750);
        kept('v0.31.0', {'v0.30.0': 10700});
        expect(check(10750).exitCode, 1);
        final above = check(10751);
        expect(above.exitCode, 0);
        expect(above.stdout, contains("v0.31.0's build 10750"));
        expect(mark(10751), '--latest');
      });

      test('a draft is not counted, nor a tag not a version', () {
        latest('v0.30.0', build: 10700);
        File(p.join(fake.path, 'releases.json')).writeAsStringSync(
          jsonEncode([
            for (final (tag, draft) in [('v0.33.0', true), ('nightly', false)])
              {
                'tag_name': tag,
                'draft': draft,
                'assets': [
                  {'name': 'update.json'},
                ],
              },
          ]),
        );
        for (final tag in ['v0.33.0', 'nightly']) {
          File(p.join(fake.path, 'assets', tag, 'update.json'))
            ..createSync(recursive: true)
            ..writeAsStringSync(jsonEncode({'build': 99999}));
        }
        expect(check(10701).exitCode, 0);
        expect(mark(10701), '--latest');
      });

      test('a kept release that cannot be read fails like the latest', () {
        latest('v0.30.0', build: 10700);
        kept('v0.30.0', {'v0.31.0': 10750});
        File(p.join(fake.path, 'assets', 'v0.31.0', 'update.json'))
            .deleteSync();
        expect(check(10751).exitCode, 1);
        expect(mark(10751), isNull);
      });
    });

    group('a draft a failed publish left is finished '
        'by the re-run', () {
      /// The release [tag] as `gh release view` answers it.
      void view(String tag, {required bool draft, required bool apk}) =>
          File(p.join(fake.path, 'view', '$tag.json'))
            ..createSync(recursive: true)
            ..writeAsStringSync(
              jsonEncode({
                'isDraft': draft,
                'assets': [
                  {'name': 'update.json'},
                  if (apk) {'name': 'ExpenseTracker-1.0.0.apk'},
                ],
              }),
            );

      int released() => run('already-released.sh', [
        'v1.0.0',
        'ExpenseTracker-1.0.0.apk',
      ]).exitCode;

      test('only a release that is not a draft, with the APK, is '
          'released', () {
        expect(released(), 1, reason: 'no release');
        view('v1.0.0', draft: true, apk: true);
        expect(released(), 1, reason: 'a draft with the APK');
        view('v1.0.0', draft: false, apk: false);
        expect(released(), 1, reason: 'published, no APK');
        view('v1.0.0', draft: false, apk: true);
        expect(released(), 0);
      });

      /// Runs the publish step's script as android.yml has it, with the
      /// scripts checked out where `publish` checks them out.
      ProcessResult publish() {
        final work = Directory(p.join(temp.path, 'work'))..createSync();
        final link = Link(p.join(work.path, 'scripts', '.github'));
        if (!link.existsSync()) {
          link.createSync(p.join(root, '.github'), recursive: true);
        }
        final apk = Directory(p.join(temp.path, 'runner', 'apk'))
          ..createSync(recursive: true);
        File(p.join(apk.path, 'ExpenseTracker.apk')).writeAsStringSync('apk');
        File(p.join(apk.path, 'test-ledger.etbk')).writeAsStringSync('book');
        File(p.join(apk.path, 'update.json')).writeAsStringSync(
          jsonEncode({
            'version': '1.0.0',
            'build': 10700,
            'notes': ['新的'],
          }),
        );
        final script =
            step('publish', "Publish the version's release")['run'] as String;
        return Process.runSync(
          'bash',
          ['-c', script],
          workingDirectory: work.path,
          environment: {
            'PATH':
                '${p.join(temp.path, 'bin')}:${Platform.environment['PATH']}',
            'FAKE': fake.path,
            'GITHUB_REPOSITORY': 'owner/repo',
            'RUNNER_TEMP': p.join(temp.path, 'runner'),
            'VERSION': '1.0.0',
            'SOURCE_SHA': 'abcdef0123456789',
          },
        );
      }

      test('the re-run uploads to the draft, marks it and makes it '
          'public', () {
        latest('v0.22.0', build: 10650);
        view('v1.0.0', draft: true, apk: true);
        final result = publish();
        expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
        expect(result.stdout, isNot(contains('already released')));
        final made = calls();
        expect(made.where((c) => c.startsWith('release create')), isEmpty);
        expect(made.any((c) => c.startsWith('release upload v1.0.0')), isTrue);
        expect(
          made.where((c) => c.startsWith('release edit v1.0.0')).single,
          allOf(contains('--draft=false'), contains('--latest')),
        );
      });

      test('a release already public is left as it is', () {
        latest('v0.22.0', build: 10650);
        view('v1.0.0', draft: false, apk: true);
        final result = publish();
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(result.stdout, contains('already released'));
        expect(
          calls().where(
            (c) => RegExp(r'^release (create|upload|edit)').hasMatch(c),
          ),
          isEmpty,
        );
      });
    });

    group('a build is read in base 10', () {
      test('leading zeros are not octal', () {
        latest('v0.22.0', build: '010700');
        final result = check(10001);
        expect(result.exitCode, 1, reason: '${result.stdout}');
        expect(result.stdout, contains('build 10700'));
        expect(mark(10001), '--latest=false');
        expect(mark(10701), '--latest');
        latest('v0.22.0', build: '09');
        final nine = check(10001);
        expect(nine.exitCode, 0, reason: '${nine.stderr}');
        expect(nine.stdout, contains("v0.22.0's build 9."));
        expect(nine.stderr, isNot(contains('value too great')));
        expect(mark(8), '--latest=false');
        expect(mark(10), '--latest');
      });

      test('the build given to the scripts is read in base 10 too', () {
        latest('v0.22.0', build: 10650);
        expect(run('build-number-check.sh', ['010651']).exitCode, 0);
        expect(run('build-number-check.sh', ['010650']).exitCode, 1);
        for (final bad in ['10651x', '-1', '', '1' * 16]) {
          final result = run('build-number-check.sh', [bad]);
          expect(result.exitCode, 1, reason: bad);
          expect(result.stdout, contains('Not a build number'), reason: bad);
          final out = p.join(temp.path, 'mark');
          final marked = run('release-mark.sh', [bad, 'v1.0.0', out]);
          expect(marked.exitCode, 1, reason: bad);
        }
      });

      test('a build that is not a number fails main, warns on a pull '
          'request, and is never marked over', () {
        for (final bad in ['10700x', '1e5', 10700.5, '']) {
          latest('v0.22.0', build: bad);
          final result = check(10701);
          expect(result.exitCode, 1, reason: '$bad');
          expect(result.stdout, contains('::error::'), reason: '$bad');
          expect(check(10701, main: false).exitCode, 0, reason: '$bad');
          expect(mark(10701), isNull, reason: '$bad');
        }
      });
    });

    test('what GitHub answers cannot start a workflow '
        'command', () {
      latest('v0.22.0', build: '1\n::error::injected%0A::set-output name=x::y');
      for (final result in [check(10701), check(10701, main: false)]) {
        final commands = [
          for (final line in '${result.stdout}'.split('\n'))
            if (line.contains('::')) line,
        ];
        expect(commands, isNotEmpty);
        for (final line in commands) {
          // Only the scripts' own commands, each on a line of its own.
          expect(line, matches(RegExp(r'^::(warning|error)::[A-Z]')));
          final body = line.substring(line.indexOf('::', 2) + 2);
          expect(body, isNot(contains('::')));
        }
        expect(result.stdout, isNot(contains('%0A')));
        expect(result.stdout, isNot(contains('set-output name')));
      }
    });

    group('keeping releases', () {
      /// Eight releases; in version order v1.0.0 is the newest (a sort by
      /// text would put v0.9.0 first).
      const eight = [
        'v0.9.0',
        'v0.10.0',
        'v0.18.0',
        'v0.19.0',
        'v0.20.0',
        'v0.21.0',
        'v0.22.0',
        'v1.0.0',
      ];

      /// [eight], with a draft older than all and a tag not a version,
      /// all a year old but for [age].
      void eightReleases({Map<String, Duration> age = const {}}) => releases([
        ('v0.1.0', true),
        ('nightly', false),
        for (final tag in eight) (tag, false),
      ], age: age);

      test('of old releases, deletes only those after the fifth newest, by '
          'version', () {
        eightReleases();
        latest('v1.0.0', build: 10700);
        final result = run('keep-releases.sh', const []);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(deleted(), unorderedEquals(['v0.18.0', 'v0.10.0', 'v0.9.0']));
        expect(
          result.stdout,
          contains('Kept: v1.0.0 v0.22.0 v0.21.0 v0.20.0 v0.19.0'),
        );
      });

      test('keeps every release of the last 30 days, however many came out '
          'since', () {
        eightReleases(
          age: {
            for (final tag in eight.skip(3)) tag: const Duration(hours: 8),
            'v0.18.0': const Duration(days: 29, hours: 23),
            'v0.10.0': const Duration(days: 30, hours: 1),
          },
        );
        latest('v1.0.0', build: 10700);
        final result = run('keep-releases.sh', const []);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(deleted(), unorderedEquals(['v0.10.0', 'v0.9.0']));
        expect(
          result.stdout,
          contains('Kept: v1.0.0 v0.22.0 v0.21.0 v0.20.0 v0.19.0 v0.18.0'),
        );
      });

      test('goes by the day each came out, not by its place in the list', () {
        // An older line mended last week: v0.9.0 is the oldest version, yet
        // phones took it days ago.
        eightReleases(age: {'v0.9.0': const Duration(days: 7)});
        latest('v1.0.0', build: 10700);
        run('keep-releases.sh', const []);
        expect(deleted(), unorderedEquals(['v0.18.0', 'v0.10.0']));
      });

      test('deletes no release whose day is not known', () {
        eightReleases();
        final file = File(p.join(fake.path, 'releases.json'));
        file.writeAsStringSync(
          jsonEncode([
            for (final release in jsonDecode(file.readAsStringSync()) as List)
              {
                ...release as Map<String, Object?>,
                if (release['tag_name'] == 'v0.10.0') 'published_at': null,
              },
          ]),
        );
        latest('v1.0.0', build: 10700);
        final result = run('keep-releases.sh', const []);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(deleted(), unorderedEquals(['v0.18.0', 'v0.9.0']));
      });

      test('never deletes the latest, a draft, or a tag not a version', () {
        eightReleases();
        latest('v0.9.0', build: 10600);
        final result = run('keep-releases.sh', const []);
        expect(result.exitCode, 0);
        expect(deleted(), unorderedEquals(['v0.18.0', 'v0.10.0']));
        for (final kept in ['v0.9.0', 'v0.1.0', 'nightly']) {
          expect(deleted(), isNot(contains(kept)));
        }
      });

      test('deletes no tag: no --cleanup-tag, no refs call', () {
        eightReleases();
        latest('v1.0.0', build: 10700);
        run('keep-releases.sh', const []);
        expect(calls(), isNotEmpty);
        for (final call in calls()) {
          expect(call, isNot(contains('--cleanup-tag')));
          expect(call, isNot(contains('/refs')));
          expect(call, isNot(contains('DELETE')));
        }
      });

      test('deletes nothing with five or fewer', () {
        releases([for (final tag in eight.skip(3)) (tag, false)]);
        latest('v1.0.0', build: 10700);
        expect(run('keep-releases.sh', const []).exitCode, 0);
        expect(deleted(), isEmpty);
      });

      test('deletes nothing when the latest cannot be read', () {
        eightReleases();
        latestFails();
        final result = run('keep-releases.sh', const []);
        expect(result.exitCode, 0);
        expect(result.stdout, contains('::warning::'));
        expect(deleted(), isEmpty);
      });
    });
  }, skip: Platform.isWindows ? 'the release scripts run in bash' : null);

  test('docs/release.md says the same about the releases kept', () {
    final text = read('docs/release.md');
    expect(text, contains('最近 30 天發布的每一版'));
    expect(text, contains('至少 5 版'));
    expect(text, isNot(contains('最近 5 個 release')));
    expect(text, isNot(contains('只留最新一版的 release')));
    expect(text, isNot(contains('舊版的 release 與標籤都保留')));
    final readme = read('README.md');
    expect(readme, contains('最近 30 天的每一版，至少 5 版'));
  });

  test('what only the settings of GitHub can promise is not written as if the '
      'repository held it', () {
    final said = {
      for (final path in [
        '.github/workflows/android.yml',
        '.github/scripts/release-mark.sh',
        '.github/CODEOWNERS',
      ])
        path: read(path)
            .split('\n')
            .map((line) => line.trim().replaceFirst(RegExp(r'^# ?'), ''))
            .join(' '),
    };
    for (final MapEntry(key: path, value: text) in said.entries) {
      for (final promise in [
        'only once approved',
        'with required reviewers',
        'two sign approvals',
        'is reviewed by the owner',
      ]) {
        expect(text.contains(promise), isFalse, reason: '$path: $promise');
      }
    }
    // Where it is said instead, with what to set.
    final approval = read('docs/release.md')
        .split('### 簽章前的核准\n')
        .last
        .split('\n### ')
        .first;
    for (final setting in [
      '現在不等人按核准',
      'Settings › Environments › `release-signing`',
      'Required reviewers',
      'Deployment branches and tags',
      'Repository secrets',
    ]) {
      expect(approval, contains(setting));
    }
    expect(said.values.first, contains('docs/release.md, 簽章前的核准'));
  });

  test('a version tag is moved by no workflow, and what would keep others from '
      'moving one is written down', () {
    for (final file in [
      ...Directory('../../.github/workflows').listSync(),
      ...Directory('../../.github/scripts').listSync(),
    ].whereType<File>()) {
      for (final line in file.readAsLinesSync()) {
        final code = line.trim();
        if (code.startsWith('#')) continue;
        for (final moving in [
          RegExp(r'git push.*(--force|-f |--delete|--tags)'),
          RegExp(r'git tag '),
          RegExp(r'--cleanup-tag'),
          RegExp(r'-X (PATCH|DELETE|PUT).*git/refs'),
        ]) {
          expect(moving.hasMatch(code), isFalse, reason: '${file.path}: $code');
        }
      }
    }
    expect(
      read('.github/workflows/android.yml').replaceAll(RegExp(r'\n *# '), ' '),
      contains('No workflow moves or deletes it; only a rule of GitHub'),
    );
    final guard = read('docs/release.md')
        .split('### 保護標籤與 release\n')
        .last
        .split('\n## ')
        .first;
    for (final setting in [
      '還沒有設',
      'New tag ruleset',
      '`v*`',
      'Restrict updates',
      'Restrict deletions',
      '不要勾 Restrict creations',
      'release immutability',
    ]) {
      expect(guard, contains(setting));
    }
  });

  test('the phone check 1.0.0 asks for each round is there, each item saying '
      'what is to be seen', () {
    expect(
      read('docs/release.md'),
      contains('照[手機實測清單](phone-checklist.md)走一次'),
    );
    final [round, once] = read('docs/phone-checklist.md')
        .split('## 三輪裡看一次就好')
        .map(
          (part) => part.split('\n').where((line) => line.startsWith('- [ ] ')),
        )
        .toList();
    // Few enough to walk through in about twenty minutes.
    expect(round.length, inInclusiveRange(10, 20));
    for (final item in [...round, ...once]) {
      expect(item, matches(RegExp(r'^- \[ \] .+→ .+$')));
    }
  });

  test('SECURITY.md verifies the file as it is published', () {
    final security = read('SECURITY.md');
    expect(security, contains('gh attestation verify ExpenseTracker-<版號>.apk'));
    expect(security, isNot(contains('verify ExpenseTracker.apk')));
    expect(security, contains('0.22.0 與更早的版本沒有'));
  });

  test('every action of every workflow and composite action is pinned to '
      'a full commit SHA, steps and reusable workflows alike', () {
    final pinned = RegExp(r'^[^@\s]+@[0-9a-f]{40}$');
    final github = Directory(p.join(root, '.github'));
    final workflows = Directory(p.join(github.path, 'workflows'))
        .listSync()
        .whereType<File>();
    final actions = Directory(p.join(github.path, 'actions'))
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => RegExp(r'^action\.ya?ml$').hasMatch(p.basename(f.path)));
    expect(actions, isNotEmpty);
    var checked = 0;
    void pin(Object? uses, String where) {
      if (uses is! String || uses.startsWith('./')) return;
      checked++;
      expect(uses, matches(pinned), reason: where);
    }

    for (final file in [...workflows, ...actions]) {
      if (!RegExp(r'\.ya?ml$').hasMatch(file.path)) continue;
      final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
      final name = p.relative(file.path, from: root);
      final stepLists = <Object?>[
        // A composite action's steps.
        (yaml['runs'] as YamlMap?)?['steps'],
      ];
      for (final job in ((yaml['jobs'] as YamlMap?)?.values ?? const [])) {
        // A job that calls a reusable workflow.
        pin((job as YamlMap)['uses'], '$name (job)');
        stepLists.add(job['steps']);
      }
      for (final list in stepLists.whereType<YamlList>()) {
        for (final step in list) {
          pin((step as YamlMap)['uses'], name);
        }
      }
    }
    expect(checked, greaterThan(10));
  });
}

/// A fake `gh` for the release scripts: answers from the files in $FAKE
/// (latest.json, latest.fail, releases.json, releases.fail,
/// assets/<tag>/update.json, view/<tag>.json for `release view`; create,
/// upload and edit only logged),
/// 404 for anything else asked of the API, and logs every call to
/// $FAKE/calls.
const _fakeGh = r'''#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
if [ "$1" = api ]; then
  shift
  jq_expr=''
  path=''
  while [ $# -gt 0 ]; do
    case "$1" in
      --paginate) ;;
      --jq) jq_expr="$2"; shift ;;
      -*) echo "fake gh: unexpected $1" >&2; exit 2 ;;
      *) path="$1" ;;
    esac
    shift
  done
  case "$path" in
    */releases/latest)
      if [ -f "$FAKE/latest.fail" ]; then cat "$FAKE/latest.fail" >&2; exit 1; fi
      if [ ! -f "$FAKE/latest.json" ]; then echo 'gh: Not Found (HTTP 404)' >&2; exit 1; fi
      body="$(cat "$FAKE/latest.json")" ;;
    */releases)
      if [ -f "$FAKE/releases.fail" ]; then cat "$FAKE/releases.fail" >&2; exit 1; fi
      body="$(cat "$FAKE/releases.json")" ;;
    *) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
  esac
  if [ -n "$jq_expr" ]; then jq -r "$jq_expr" <<< "$body"; else echo "$body"; fi
  exit 0
fi
if [ "$1 $2" = 'release download' ]; then
  tag="$3"
  dir=''
  while [ $# -gt 0 ]; do
    if [ "$1" = --dir ]; then dir="$2"; fi
    shift
  done
  if [ ! -f "$FAKE/assets/$tag/update.json" ]; then
    echo 'release asset not found' >&2
    exit 1
  fi
  cp "$FAKE/assets/$tag/update.json" "$dir/"
  exit 0
fi
if [ "$1 $2" = 'release view' ]; then
  tag="$3"
  jq_expr=''
  shift 3
  while [ $# -gt 0 ]; do
    if [ "$1" = --jq ]; then jq_expr="$2"; shift; fi
    shift
  done
  if [ ! -f "$FAKE/view/$tag.json" ]; then echo 'release not found' >&2; exit 1; fi
  if [ -n "$jq_expr" ]; then jq -r "$jq_expr" "$FAKE/view/$tag.json"; else cat "$FAKE/view/$tag.json"; fi
  exit 0
fi
case "$1 $2" in
  'release delete'|'release create'|'release upload'|'release edit') exit 0 ;;
esac
echo "fake gh: unexpected $*" >&2
exit 2
''';
