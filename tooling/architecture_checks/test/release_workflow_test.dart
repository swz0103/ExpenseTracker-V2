import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The release workflow (android.yml) and what the docs say of it.
///
/// - SEC-06, TST-08: the versionCode is a fixed base plus the run number,
///   never the bare run number (which restarts when the workflow is
///   renamed or recreated), and main refuses a build not above the
///   latest release's.
/// - TST-06: the newest five releases are kept for rolling back, and the
///   three documents that describe it say the same.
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
    expect(
      play,
      contains(r'--build-number=$((BUILD_BASE + GITHUB_RUN_NUMBER))'),
    );
    final sign = step('sign', 'Sign with the release key')['run'] as String;
    expect(sign, contains(r'build="$(cat "$RUNNER_TEMP/apk/build.txt")"'));
    expect(sign, contains(r'--argjson build "$build"'));
  });

  test('main refuses a build number not above the latest release\'s, '
      'before building', () {
    final names = [for (final s in steps('build')) s['name']];
    const check = "The build number is above the latest release's";
    expect(names, contains(check));
    expect(names.indexOf(check), lessThan(names.indexOf('Build the APK')));
    final run = step('build', check)['run'] as String;
    expect(run, contains(r'build=$((BUILD_BASE + GITHUB_RUN_NUMBER))'));
    expect(run, contains('releases/latest'));
    expect(run, contains(r'(( build <= latest ))'));
    expect(run, contains('exit 1'));
    expect(
      (step('build', check)['env'] as YamlMap)['MAIN'],
      r"${{ github.event_name == 'workflow_run' }}",
    );
  });

  test('the newest five releases are kept, their tags never deleted', () {
    final keep = steps('publish').last;
    expect(keep['name'], 'Keep the newest five releases');
    expect((keep['env'] as YamlMap)['KEEP'], 5);
    final run = keep['run'] as String;
    expect(run, contains('gh release delete'));
    expect(run, isNot(contains('--cleanup-tag')));
    expect(run, isNot(contains('git/refs/tags')));
    // The latest is never deleted, whatever the order.
    expect(run, contains(r'if [ "$old" = "$latest" ]; then continue; fi'));
    // Nothing else deletes a release or a tag.
    expect(
      RegExp(r'gh release delete|-X DELETE').allMatches(source),
      hasLength(1),
    );
  });

  test('the docs say the same about the releases kept', () {
    for (final path in const [
      'docs/adr/0011-version-numbers.md',
      'docs/android.md',
      'docs/development.md',
    ]) {
      final text = read(path);
      expect(text, contains('最近 5 個 release'), reason: path);
      expect(text, isNot(contains('只留最新一版的 release')), reason: path);
      expect(text, isNot(contains('舊版的 release 與標籤都保留')), reason: path);
    }
  });

  test('SECURITY.md verifies the file as it is published', () {
    final security = read('SECURITY.md');
    expect(security, contains('gh attestation verify ExpenseTracker-<版號>.apk'));
    expect(security, isNot(contains('verify ExpenseTracker.apk')));
    expect(security, contains('0.22.0 與更早的版本沒有'));
  });

  test('every action of every workflow is pinned to a full commit SHA', () {
    final pinned = RegExp(r'^[^@\s]+@[0-9a-f]{40}$');
    final files = Directory(p.join(root, '.github', 'workflows'))
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.yml') || f.path.endsWith('.yaml'));
    for (final file in files) {
      final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
      for (final job in (yaml['jobs'] as YamlMap).values) {
        for (final step in ((job as YamlMap)['steps'] as YamlList?) ?? []) {
          final uses = (step as YamlMap)['uses'];
          if (uses is! String || uses.startsWith('./')) continue;
          expect(uses, matches(pinned), reason: p.basename(file.path));
        }
      }
    }
  });
}
