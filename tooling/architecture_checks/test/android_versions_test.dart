import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The app says it runs on Android 7 and is made for the newest
/// (minSdk and targetSdk), and was only ever opened on Android 14:
/// android-versions.yml opens it on both ends.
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

  test('on each, the test app is opened and the device tests run', () {
    final lines = script().trim().split('\n');
    const app = 'io.github.swz0103.expensetracker.dev';
    expect(lines.first, contains('launch-check.sh'));
    expect(lines.first, endsWith(app));
    // The tests' build is signed with another key: it could not be put
    // over the one opened.
    expect(lines[lines.length - 2], 'adb uninstall $app');
    expect(lines.last, contains(':app:connectedSideloadDebugAndroidTest'));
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
}
