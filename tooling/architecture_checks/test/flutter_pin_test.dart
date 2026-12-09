import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// Every workflow pins the same Flutter SDK (R114-4). The Gradle lockfiles
/// hold the libraries the SDK's Android embedding brings, so the release
/// builds (android.yml) and the workflow that writes the locks
/// (gradle-locks.yml) must resolve them with one SDK; and a bump touches a
/// workflow file, which is what makes gradle-locks.yml run
/// (gradle_locking_test.dart checks its triggers).
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  final workflows =
      Directory(p.join(root, '.github', 'workflows'))
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.yml') || f.path.endsWith('.yaml'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  /// `workflow name -> pins`, from every `subosito/flutter-action` step.
  Map<String, List<String>> pins() {
    final found = <String, List<String>>{};
    for (final file in workflows) {
      final name = p.basename(file.path);
      final yaml = loadYaml(file.readAsStringSync()) as YamlMap;
      for (final job in ((yaml['jobs'] as YamlMap?) ?? YamlMap()).values) {
        for (final step in ((job as YamlMap)['steps'] as YamlList?) ?? []) {
          final uses = (step as YamlMap)['uses'];
          if (uses is! String || !uses.startsWith('subosito/flutter-action@')) {
            continue;
          }
          final version = (step['with'] as YamlMap?)?['flutter-version'];
          expect(
            version,
            isA<String>(),
            reason: '$name sets up Flutter without a quoted flutter-version',
          );
          (found[name] ??= []).add(version as String);
        }
      }
    }
    return found;
  }

  test('every workflow pins one and the same Flutter version', () {
    final found = pins();
    expect(found, isNotEmpty);
    final versions = {for (final v in found.values) ...v};
    expect(
      versions,
      hasLength(1),
      reason:
          'the workflows pin different Flutter versions ($found); bump them '
          'together, and commit the lockfiles gradle-locks.yml then writes',
    );
    expect(versions.single, matches(RegExp(r'^\d+\.\d+\.\d+$')));
    // The builds that check the locks and the one that writes them.
    expect(found.keys, containsAll(['android.yml', 'gradle-locks.yml']));
  });

  test('the docs and the Gradle comment name the version pinned', () {
    // Each names the SDK a build uses: docs/development.md what to install,
    // build.gradle.kts what the SDK numbers written there came from
    // (R116-6). docs/android.md names the version the Android template
    // was made with, a fact of the past, so it is not held here.
    final pinned = {for (final v in pins().values) ...v}.single;
    for (final path in const [
      'docs/development.md',
      'apps/expense_tracker/android/app/build.gradle.kts',
    ]) {
      final named = {
        for (final m in RegExp(
          r'Flutter (\d+\.\d+\.\d+)',
        ).allMatches(File(p.join(root, path)).readAsStringSync()))
          m[1]!,
      };
      expect(named, {
        pinned,
      }, reason: '$path names Flutter $named; the workflows pin $pinned');
    }
  });

  test('flutter-version is set nowhere but in a flutter-action step', () {
    // A pin written some other way (an env variable, a matrix) would slip
    // past the test above.
    final counted = pins().values.fold<int>(0, (n, v) => n + v.length);
    final written = workflows
        .map(
          (f) =>
              RegExp(r'flutter-version\s*:')
                  .allMatches(f.readAsStringSync())
                  .length,
        )
        .fold<int>(0, (n, c) => n + c);
    expect(written, counted);
  });
}
