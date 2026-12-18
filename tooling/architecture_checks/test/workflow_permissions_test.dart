import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// A job that may write to the repository runs nothing the branch or a
/// package brings: building runs the packages' build hooks and the
/// tooling's own code, so the build has a read-only token and hands its
/// output on as an artifact; only a small job that builds nothing takes
/// it and pushes (as android.yml keeps building, signing and publishing
/// apart).
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));

  test('no job that can write the repository builds or runs its code', () {
    final faults = <String>[];
    final dir = Directory(p.join(root, '.github', 'workflows'));
    for (final file in dir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.yml'),
    )) {
      faults.addAll(
        writersThatBuild(p.basename(file.path), file.readAsStringSync()),
      );
    }
    expect(faults, isEmpty);
  });

  test('the check finds a writing job that builds, by its own permissions '
      'or the workflow\'s', () {
    const building = '''
permissions:
  contents: write
jobs:
  build:
    steps:
      - uses: actions/checkout@abc
      - run: flutter build web
  read:
    permissions:
      contents: read
    steps:
      - run: flutter build web
  push:
    steps:
      - uses: actions/download-artifact@abc
      - run: git push
''';
    expect(writersThatBuild('w.yml', building), [
      'w.yml: build can write and runs `flutter build web`',
    ]);
    const hooked = '''
jobs:
  build:
    permissions:
      contents: write
    steps:
      - uses: subosito/flutter-action@abc
      - uses: ./.github/actions/thing
''';
    expect(writersThatBuild('h.yml', hooked), [
      'h.yml: build can write and runs `subosito/flutter-action@abc`',
      'h.yml: build can write and runs `./.github/actions/thing`',
    ]);
  });
}

/// A toolchain that runs a package's or the build's own code.
final _builds = RegExp(r'\b(flutter|dart|gradlew|gradle|pub get|npm)\b');

/// Each job of the workflow [text] (named [file]) whose token may write
/// the repository's contents, with each step that runs the branch's code
/// or a toolchain: a `run` naming a build tool, a toolchain's setup, or a
/// local action.
List<String> writersThatBuild(String file, String text) {
  final workflow = loadYaml(text) as YamlMap;
  final faults = <String>[];
  for (final MapEntry(:key, :value) in (workflow['jobs'] as YamlMap).entries) {
    final job = value as YamlMap;
    final permissions = job['permissions'] ?? workflow['permissions'];
    final writes = switch (permissions) {
      'write-all' => true,
      final YamlMap map => map['contents'] == 'write',
      _ => false,
    };
    if (!writes) continue;
    for (final step
        in (job['steps'] as YamlList? ?? YamlList()).cast<YamlMap>()) {
      final uses = '${step['uses'] ?? ''}';
      final run = '${step['run'] ?? ''}';
      if (uses.startsWith('./') ||
          uses.contains('flutter-action') ||
          uses.contains('setup-dart')) {
        faults.add('$file: $key can write and runs `$uses`');
      } else if (_builds.hasMatch(run)) {
        faults.add('$file: $key can write and runs `${run.trim()}`');
      }
    }
  }
  return faults;
}
