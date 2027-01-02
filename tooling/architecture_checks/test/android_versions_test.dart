import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The app says it runs on Android 7 and is made for the newest
/// (minSdk and targetSdk), and was only ever opened on Android 14:
/// android-versions.yml opens it on both ends, and updates it there from
/// the version before, as phones do.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  String read(String path) => File(p.join(root, path)).readAsStringSync();
  final workflow =
      loadYaml(read('.github/workflows/android-versions.yml')) as YamlMap;
  final jobs = workflow['jobs'] as YamlMap;
  final phone = jobs['phone'] as YamlMap;

  String script() => [
    for (final step in phone['steps'] as YamlList)
      if ((step as YamlMap)['with'] case final YamlMap inputs)
        if (inputs['script'] case final String script) script,
  ].single;

  test('the app is opened on the oldest and the newest Android it is '
      'built for', () {
    final gradle = read('apps/expense_tracker/android/app/build.gradle.kts');
    int sdk(String name) =>
        int.parse(RegExp('$name = (\\d+)').firstMatch(gradle)![1]!);
    final strategy = phone['strategy'] as YamlMap;
    expect((strategy['matrix'] as YamlMap)['api'], [
      sdk('minSdk'),
      sdk('targetSdk'),
    ]);
    // One version's failure must not hide the other's.
    expect(strategy['fail-fast'], isFalse);
  });

  test('on each, the test app is opened, updated from the version before, '
      'and the device tests run', () {
    const app = 'io.github.swz0103.expensetracker.dev';
    const apks = r'$RUNNER_TEMP/apks';
    final lines = script().trim().split('\n');
    // Uninstalled in between: the update starts from a phone without the
    // app, and the device tests' build is signed with another key, so it
    // could not be put over the one opened.
    expect(lines.take(4), [
      'bash .github/scripts/launch-check.sh "$apks/now.apk" $app',
      'adb uninstall $app',
      'bash .github/scripts/update-check.sh '
          '"$apks/before.apk" "$apks/now.apk" $app',
      'adb uninstall $app',
    ]);
    expect(
      lines.last,
      'bash .github/scripts/device-tests.sh '
      '"$apks/device.apk" "$apks/device-tests.apk" $app',
    );
    // Gradle would stream them: it builds them, no more.
    final runs = [
      for (final step in phone['steps'] as YamlList)
        '${(step as YamlMap)['run'] ?? ''}',
    ].join();
    expect(runs, contains(':app:assembleSideloadDebugAndroidTest'));
    expect('$runs${script()}', isNot(contains(':app:connected')));
  });

  test('the version before and this one are signed alike once both are '
      'built, before the phones are handed them', () {
    final steps = [
      for (final step in (jobs['apks'] as YamlMap)['steps'] as YamlList)
        '${(step as YamlMap)['run'] ?? step['uses']}',
    ];
    final signed = steps.indexOf(
      r'bash .github/scripts/sign-alike.sh '
      r'"$RUNNER_TEMP/apks/before.apk" "$RUNNER_TEMP/apks/now.apk"',
    );
    final built = steps.lastIndexWhere((s) => s.contains('flutter build apk'));
    final handed = steps.indexWhere((s) => s.contains('upload-artifact'));
    expect(signed, allOf(greaterThan(built), lessThan(handed)));
    expect(built, isNonNegative);
  });

  test('the oldest Android is given less memory than its kernel dies with', () {
    final rams = {
      for (final more
          in ((phone['strategy'] as YamlMap)['matrix'] as YamlMap)['include']
              as YamlList)
        (more as YamlMap)['api']: more['ram'],
    };
    expect(rams, {24: '2048M', 36: '4096M'});
    expect(
      [
        for (final step in phone['steps'] as YamlList)
          if ((step as YamlMap)['with'] case final YamlMap inputs)
            ?inputs['ram-size'],
      ],
      [r'${{ matrix.ram }}'],
    );
  });

  test('Flutter writes the gradlew the device tests are run with, which the '
      'repository does not hold', () {
    final steps = [
      for (final step in phone['steps'] as YamlList)
        '${(step as YamlMap)['run'] ?? step['with']}',
    ];
    final used = steps.indexWhere((s) => s.contains('./gradlew --no-daemon'));
    final written = steps.indexWhere((s) => s.contains('flutter build apk'));
    expect(used, isNonNegative);
    expect(written, allOf(isNonNegative, lessThan(used)));
  });

  test('every week, and for a change of the Android side or of the '
      'version', () {
    final on = workflow['on'] as YamlMap;
    expect(on.containsKey('schedule'), isTrue);
    expect(
      (on['pull_request'] as YamlMap)['paths'],
      containsAll([
        'apps/expense_tracker/android/**',
        'apps/expense_tracker/pubspec.yaml',
        '.github/workflows/android-versions.yml',
      ]),
    );
  });

  test('publishing does not wait for it, and the release steps say so', () {
    final release = loadYaml(read('.github/workflows/android.yml')) as YamlMap;
    final after = (release['on'] as YamlMap)['workflow_run'] as YamlMap;
    expect(after['workflows'], ['V2 integration validation']);
    expect(read('docs/release.md'), contains('`Android versions`'));
    // A required check's name would make every merge wait for it.
    expect(
      jobs.keys.toSet().intersection({'build', 'dart', 'flutter-host'}),
      isEmpty,
    );
  });

  group('the version people have while one is being made', () {
    late Directory temp;
    setUp(() {
      temp = Directory.systemTemp.createTempSync('version_before');
      _tool(temp, 'git', r'''
[ "$1" = ls-remote ] || exit 2
for tag in v0.9.0 v0.29.0 v0.30.0 v0.30.1 v0.31.0 v1.0.0-rc1 v0.30.0-old; do
  printf 'abc\trefs/tags/%s\n' "$tag"
done
''');
    });
    tearDown(() => temp.deleteSync(recursive: true));

    ProcessResult before(String version) => Process.runSync('bash', [
      p.join(root, '.github', 'scripts', 'version-before.sh'),
      version,
    ], environment: _path(temp));

    test('is the highest tagged below it', () {
      expect('${before('0.31.0').stdout}'.trim(), 'v0.30.1');
      expect('${before('0.30.0').stdout}'.trim(), 'v0.29.0');
      // Not tagged yet, and above every one that is.
      expect('${before('1.0.0').stdout}'.trim(), 'v0.31.0');
      // By number, not by letter: 0.9 is before 0.29.
      expect('${before('0.29.0').stdout}'.trim(), 'v0.9.0');
    });

    test('none: said, not guessed', () {
      final none = before('0.1.0');
      expect(none.exitCode, isNot(0));
      expect(none.stderr, contains('No version is tagged below 0.1.0'));
      expect(none.stdout, isEmpty);
    });
  });

  group('signing alike', () {
    late Directory temp;
    setUp(() {
      temp = Directory.systemTemp.createTempSync('sign_alike');
      _tool(temp, 'keytool', 'exit 0');
    });
    tearDown(() => temp.deleteSync(recursive: true));

    /// What it says of two APKs, the [signer] telling whose each is.
    ProcessResult signed(String signer) {
      final tools = Directory(p.join(temp.path, 'build-tools', '36.0.0'))
        ..createSync(recursive: true);
      _tool(temp, 'apksigner', '[ "\$1" = sign ] && exit 0\n$signer');
      File(p.join(temp.path, 'bin', 'apksigner'))
          .renameSync(p.join(tools.path, 'apksigner'));
      return Process.runSync(
        'bash',
        [
          p.join(root, '.github', 'scripts', 'sign-alike.sh'),
          'before.apk',
          'now.apk',
        ],
        environment: {..._path(temp), 'ANDROID_HOME': temp.path},
      );
    }

    test('passes APKs of one signer alone', () {
      const line = 'echo "Signer #1 certificate SHA-256 digest:';
      final alike = signed('$line 06819c"');
      expect(alike.exitCode, 0, reason: '${alike.stdout}${alike.stderr}');
      final other = signed('$line \$3"');
      expect(other.exitCode, isNot(0));
      expect(other.stdout, contains('not signed alike'));
      expect(signed('exit 1').exitCode, isNot(0));
    });
  });

  // The phone is a fake `adb`: what the app would keep after each
  // installing is a file here. A real emulator runs it in the workflow.
  group('the update check', () {
    late Directory temp;
    setUp(() {
      temp = Directory.systemTemp.createTempSync('update_check');
      _tool(temp, 'adb', _fakeAdb);
      for (final apk in ['before', 'now']) {
        File(p.join(temp.path, '$apk.apk')).writeAsStringSync(apk);
      }
    });
    tearDown(() => temp.deleteSync(recursive: true));

    /// A backup as the app keeps one, its header alone: the ledger's keys,
    /// its history, the change it stands at and its records.
    void keeps(
      String apk, {
      String keys = 'k1',
      String history = 'h1',
      int revision = 10,
      int rows = 300,
    }) {
      final header = utf8.encode(
        jsonEncode({
          'backupId': 'a-$apk~$history',
          'keyring': jsonEncode({'id': keys}),
          'revision': revision,
          'rows': rows,
        }),
      );
      File(p.join(temp.path, '$apk.keeps')).writeAsBytesSync([
        ...utf8.encode('ETV2BK3\n'),
        ...(ByteData(4)..setUint32(0, header.length)).buffer.asUint8List(),
        ...header,
        ...List.filled(64, 7),
      ]);
    }

    ProcessResult check() => Process.runSync(
      'bash',
      [
        p.join(root, '.github', 'scripts', 'update-check.sh'),
        p.join(temp.path, 'before.apk'),
        p.join(temp.path, 'now.apk'),
        'an.app.dev',
      ],
      environment: {
        ..._path(temp),
        'PHONE': temp.path,
        'RUNNER_TEMP': temp.path,
        'PAUSE': '0',
        'TRIES': '2',
        'PATIENCE': '1',
      },
    );

    /// The check fails, saying [why].
    void refused(String why) {
      final run = check();
      expect(run.exitCode, isNot(0), reason: '${run.stdout}');
      expect(run.stdout, contains('::error::$why'));
    }

    test('the same book opened by the new version passes', () {
      keeps('before');
      keeps('now');
      final run = check();
      expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
      expect(run.stdout, contains('opens the book'));
    });

    test('so does one the new version added records to by itself', () {
      keeps('before');
      keeps('now', revision: 12, rows: 301);
      expect(check().exitCode, 0);
    });

    test('another book, or one that lost records, does not', () {
      keeps('before');
      const other = 'The book after the update is not the one from before.';
      keeps('now', keys: 'k2');
      refused(other);
      keeps('now', history: 'h2');
      refused(other);
      keeps('now', rows: 299);
      refused(other);
      keeps('now', revision: 9);
      refused(other);
    });

    test('a new version that does not open the book fails: the copy kept '
        'before the update is not taken for its own', () {
      keeps('before');
      refused('The app kept no copy of its book after the update');
    });

    test('a version before that made no book fails too', () {
      keeps('now');
      refused('The app kept no copy of its book before the update');
    });

    test('a new version that stops, or cannot be put over the old, fails', () {
      keeps('before');
      keeps('now');
      File(p.join(temp.path, 'now.stops')).createSync();
      refused('The app stopped after the update.');
      File(p.join(temp.path, 'now.refused')).createSync();
      refused('The new version could not be installed over the one before.');
    });

    test('a phone that never answers an install fails, and is said to', () {
      keeps('before');
      keeps('now');
      File(p.join(temp.path, 'now.hangs')).createSync();
      refused('The new version could not be installed over the one before.');
    }, timeout: const Timeout(Duration(seconds: 20)));
  });

  // `am instrument` ends well whatever the tests did.
  group('the device tests', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('device_tests'));
    tearDown(() => temp.deleteSync(recursive: true));

    /// The script's run on a phone that answers `am instrument` with
    /// [tests] and an install with [install].
    ProcessResult run(String tests, {String install = 'echo Success'}) {
      _tool(temp, 'adb', '''
echo "\$*" >> "${p.join(temp.path, 'asked')}"
case "\$1" in
  install) $install ;;
  shell) $tests ;;
esac
''');
      return Process.runSync(
        'bash',
        [
          p.join(root, '.github', 'scripts', 'device-tests.sh'),
          'app.apk',
          'tests.apk',
          'an.app.dev',
        ],
        environment: {..._path(temp), 'PATIENCE': '1', 'RUN': '1'},
      );
    }

    test('pass when the phone ran some and all of them did', () {
      final passed = run(r"printf 'Time: 2.5\n\nOK (35 tests)\n'");
      expect(passed.exitCode, 0, reason: '${passed.stdout}');
      expect(File(p.join(temp.path, 'asked')).readAsLinesSync(), [
        'install --no-streaming -r -t app.apk',
        'install --no-streaming -r -t -g tests.apk',
        'shell am instrument -w '
            'an.app.dev.test/androidx.test.runner.AndroidJUnitRunner',
      ]);
      expect(run("echo 'OK (1 test)'").exitCode, 0);
    });

    test('fail, with what the phone said, when one did not, none ran, the '
        'app stopped or they never end', () {
      for (final said in [
        'There was 1 failure: FAILURES!!! Tests run: 35,  Failures: 1',
        'OK (0 tests)',
        'INSTRUMENTATION_RESULT: shortMsg=Process crashed.',
        '',
      ]) {
        final failed = run("echo '$said'");
        expect(failed.exitCode, isNot(0), reason: said);
        expect(failed.stdout, contains(said));
        expect(failed.stdout, contains('::error::The device tests did not'));
      }
      expect(run("echo 'OK (35 tests)'; sleep 20").exitCode, isNot(0));
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('fail when the phone does not take them, or never answers', () {
      for (final install in ['exit 1', 'sleep 20']) {
        final failed = run("echo 'OK (35 tests)'", install: install);
        expect(failed.exitCode, isNot(0));
        expect(failed.stdout, contains('could not be installed'));
      }
    }, timeout: const Timeout(Duration(seconds: 15)));
  });

  // Android 7 now and then never answers one that is streamed to it.
  test('no script streams an app to the phone, nor waits for ever', () {
    final scripts = Directory(p.join(root, '.github', 'scripts'))
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sh'));
    final installs = [
      for (final script in scripts)
        for (final line in script.readAsLinesSync())
          if (line.contains('adb install')) line.trim(),
    ];
    expect(installs, hasLength(4));
    expect(
      installs,
      everyElement(
        startsWith(r'timeout "${PATIENCE:-180}" adb install --no-streaming '),
      ),
    );
  });
}

Map<String, String> _path(Directory temp) => {
  'PATH': '${p.join(temp.path, 'bin')}:${Platform.environment['PATH']}',
};

/// A tool of [temp]'s own that stands in for the real one.
void _tool(Directory temp, String name, String script) {
  final file = File(p.join(temp.path, 'bin', name))
    ..createSync(recursive: true)
    ..writeAsStringSync('#!/usr/bin/env bash\n$script');
  Process.runSync('chmod', ['+x', file.path]);
}

/// A phone in the folder $PHONE: `installed` names the APK on it, `cloud`
/// is the folder the app keeps its copy in. Opening the app keeps
/// `<apk>.keeps` there when the app has one and the folder is empty;
/// `<apk>.stops` is an app that stops as it opens, `<apk>.refused` an APK
/// the phone does not take, `<apk>.hangs` one it never answers for.
const _fakeAdb = r'''
cloud="$PHONE/cloud"
apk="$(cat "$PHONE/installed" 2> /dev/null)"
command="$1"
shift
case "$command" in
  root | wait-for-device | logcat) exit 0 ;;
  install)
    new="$(cat "${@: -1}")"
    [ -e "$PHONE/$new.refused" ] && exit 1
    [ -e "$PHONE/$new.hangs" ] && sleep 30
    echo "$new" > "$PHONE/installed"
    ;;
  exec-out) cat "$cloud"/* ;;
  shell)
    case "$*" in
      monkey*)
        mkdir -p "$cloud"
        if [ -e "$PHONE/$apk.keeps" ] && [ -z "$(ls "$cloud")" ]; then
          cp "$PHONE/$apk.keeps" "$cloud/copy.etbk"
        fi
        ;;
      pidof*) [ ! -e "$PHONE/$apk.stops" ] ;;
      ls*) ls "$cloud" ;;
      rm*) rm "$cloud"/* ;;
      input*) exit 0 ;;
      *) echo "fake adb: unexpected shell $*" >&2; exit 2 ;;
    esac
    ;;
  *) echo "fake adb: unexpected $command" >&2; exit 2 ;;
esac
''';
