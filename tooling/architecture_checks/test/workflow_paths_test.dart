import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The code workflows start only when a changed file
/// matches their `paths`, and `modules/**` was missing from all of them,
/// so a change to the budgets, loans, reports, cards or recurring numbers
/// ran no test at all. The lists are derived here from what is on disk,
/// so a new top-level directory cannot be skipped the same way.
///
/// - The validation (push and pull request) analyzes and tests every
///   package: every top-level directory that holds a pubspec.yaml or a
///   Gradle build file is in both lists.
/// - The Android build (pull request) and the web preview (push and pull
///   request) build the app: every top-level directory the app reaches
///   through path dependencies is in their lists.
/// - `build` is a required check like the validation's `dart` and
///   `flutter-host`, and GitHub waits for a required check that never
///   starts for ever: on a pull request the web preview's `build` runs
///   for exactly what the validation runs for.
///
/// emulator.yml is left out on purpose: it runs only for the ledger, its
/// store and the bench.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));

  List<String> paths(String file, String event) {
    final on =
        (loadYaml(
              File(p.join(root, '.github', 'workflows', file))
                  .readAsStringSync(),
            ) as YamlMap)['on']
            as YamlMap;
    return ((on[event] as YamlMap)['paths'] as YamlList)
        .cast<String>()
        .toList();
  }

  const buildFiles = {
    'pubspec.yaml',
    'build.gradle',
    'build.gradle.kts',
    'settings.gradle',
    'settings.gradle.kts',
  };
  const skipped = {'build', 'node_modules'};

  bool holdsCode(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      final name = p.basename(entity.path);
      if (entity is File && buildFiles.contains(name)) return true;
      if (entity is Directory &&
          !name.startsWith('.') &&
          !skipped.contains(name) &&
          holdsCode(entity)) {
        return true;
      }
    }
    return false;
  }

  /// Top-level directories holding a package or a Gradle build.
  final codeDirs = [
    for (final entity in Directory(root).listSync(followLinks: false))
      if (entity is Directory &&
          !p.basename(entity.path).startsWith('.') &&
          holdsCode(entity))
        p.basename(entity.path),
  ]..sort();

  /// Top-level directories of the app and every package it reaches
  /// through path dependencies.
  Set<String> appDirs() {
    final seen = <String>{};
    final queue = [p.join(root, 'apps', 'expense_tracker')];
    while (queue.isNotEmpty) {
      final package = p.normalize(queue.removeLast());
      if (!seen.add(package)) continue;
      final pubspec = loadYaml(
        File(p.join(package, 'pubspec.yaml')).readAsStringSync(),
      ) as YamlMap;
      for (final section in ['dependencies', 'dev_dependencies']) {
        final deps = pubspec[section];
        if (deps is! YamlMap) continue;
        for (final dep in deps.values) {
          if (dep is YamlMap && dep['path'] is String) {
            queue.add(p.join(package, dep['path'] as String));
          }
        }
      }
    }
    return {
      for (final package in seen)
        p.split(p.relative(package, from: root)).first,
    };
  }

  test('the code directories are found', () {
    // A sanity floor: if the walk finds less, the checks below are empty.
    expect(
      codeDirs,
      containsAll(['apps', 'infrastructure', 'modules', 'packages', 'tooling']),
    );
    expect(appDirs(), containsAll(['apps', 'modules', 'packages']));
  });

  test('the validation runs for a change in any code directory', () {
    for (final event in ['push', 'pull_request']) {
      final listed = paths('integration-validation.yml', event);
      for (final dir in codeDirs) {
        expect(listed, contains('$dir/**'), reason: '$event: $dir');
      }
    }
  });

  test('the Android build and the web preview run for a change in any '
      'directory the app is built from', () {
    final dirs = appDirs();
    final lists = {
      'android.yml pull_request': paths('android.yml', 'pull_request'),
      'web-preview.yml push': paths('web-preview.yml', 'push'),
      'web-preview.yml pull_request': paths('web-preview.yml', 'pull_request'),
    };
    lists.forEach((name, listed) {
      for (final dir in dirs) {
        expect(listed, contains('$dir/**'), reason: '$name: $dir');
      }
    });
  });

  test('a pull request that runs the validation gets a build too: both are '
      'required to merge', () {
    expect(
      paths('web-preview.yml', 'pull_request'),
      unorderedEquals(paths('integration-validation.yml', 'pull_request')),
    );
  });
}
