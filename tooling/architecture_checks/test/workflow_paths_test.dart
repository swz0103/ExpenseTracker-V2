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
/// - The validation of a push analyzes and tests every package: every
///   top-level directory that holds a pubspec.yaml or a Gradle build file
///   is in its list.
/// - The Android build (pull request) and the web preview (push) build the
///   app: every top-level directory the app reaches through path
///   dependencies is in their lists.
/// - GitHub waits for ever for a required check that never starts: on a
///   pull request the workflows that give them have no list at all.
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

  test('the validation runs for a push to any code directory', () {
    final listed = paths('integration-validation.yml', 'push');
    for (final dir in codeDirs) {
      expect(listed, contains('$dir/**'), reason: dir);
    }
  });

  test('the Android build and the web preview run for a change in any '
      'directory the app is built from', () {
    final dirs = appDirs();
    final lists = {
      'android.yml pull_request': paths('android.yml', 'pull_request'),
      'web-preview.yml push': paths('web-preview.yml', 'push'),
    };
    lists.forEach((name, listed) {
      for (final dir in dirs) {
        expect(listed, contains('$dir/**'), reason: '$name: $dir');
      }
    });
  });

  test('every check a merge needs starts on every pull request, one that '
      'changes only documents too', () {
    // As the branch rules name them (docs/release.md, 分支保護).
    final row = RegExp(r'^\| 必過的檢查 \| (.*) \|$', multiLine: true).firstMatch(
      File(p.join(root, 'docs', 'release.md')).readAsStringSync(),
    )![1]!;
    final required = {
      for (final name in RegExp('`([^`]+)`').allMatches(row)) name[1]!,
    };
    expect(required, containsAll(['dart', 'flutter-host', 'build']));

    final always = <String>{};
    for (final file in Directory(
      p.join(root, '.github', 'workflows'),
    ).listSync().whereType<File>()) {
      final workflow = loadYaml(file.readAsStringSync()) as YamlMap;
      if (workflow['on'] case {'pull_request': final YamlMap? pull}
          when {...?pull?.keys}.difference({'branches'}).isEmpty) {
        always.addAll((workflow['jobs'] as YamlMap).keys.cast<String>());
      }
    }
    expect(required.difference(always), isEmpty, reason: 'may never start');
  });
}
