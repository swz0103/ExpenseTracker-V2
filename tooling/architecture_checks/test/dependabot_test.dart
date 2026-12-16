import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// Dependabot's pub updates cover every package that keeps a lockfile
/// (CI-1): a package left out would keep its versions while the others
/// move, and the lockfile check (lockfile_consistency_test.dart) would
/// then fail on the next update, or a fix would never reach it.
void main() {
  test('every package with a lockfile is in Dependabot\'s pub updates', () {
    final root = p.normalize(p.join(Directory.current.path, '..', '..'));
    final config = loadYaml(
      File(p.join(root, '.github', 'dependabot.yml')).readAsStringSync(),
    ) as YamlMap;
    final pub = (config['updates'] as YamlList).cast<YamlMap>().firstWhere(
      (u) => u['package-ecosystem'] == 'pub',
    );
    final listed = {
      for (final d in pub['directories'] as YamlList) (d as String),
    };
    final locked = <String>{};
    for (final top in [
      'apps',
      'packages',
      'modules',
      'infrastructure',
      'tooling',
    ]) {
      final dir = Directory(p.join(root, top));
      if (!dir.existsSync()) continue;
      for (final lock in dir.listSync(recursive: true)) {
        if (lock is! File || p.basename(lock.path) != 'pubspec.lock') continue;
        final rel = p.relative(p.dirname(lock.path), from: root);
        if (p.split(rel).any((s) => s.startsWith('.') || s == 'build')) {
          continue;
        }
        locked.add('/${p.split(rel).join('/')}');
      }
    }
    expect(locked, isNotEmpty);
    expect(locked.difference(listed), isEmpty, reason: 'not updated');
    expect(listed.difference(locked), isEmpty, reason: 'no such package');
  });

  test('a dependency Dependabot is told to leave alone is held from the '
      'version every package pins, and only above it (TST-10)', () {
    final root = p.normalize(p.join(Directory.current.path, '..', '..'));
    final config = loadYaml(
      File(p.join(root, '.github', 'dependabot.yml')).readAsStringSync(),
    ) as YamlMap;
    final pub = (config['updates'] as YamlList).cast<YamlMap>().firstWhere(
      (u) => u['package-ecosystem'] == 'pub',
    );
    final ignored = (pub['ignore'] as YamlList?)?.cast<YamlMap>() ?? [];
    expect(
      ignored.map((i) => i['dependency-name']),
      contains('sqlite3'),
      reason:
          'sqlite3 is pinned for SQLCipher; without an ignore its '
          'update is proposed every week and can never pass',
    );
    for (final entry in ignored) {
      final name = entry['dependency-name'] as String;
      final versions = (entry['versions'] as YamlList).cast<String>();
      expect(versions, hasLength(1), reason: name);
      final above = RegExp(r'^>\s*(\S+)$').firstMatch(versions.single);
      expect(above, isNotNull, reason: '$name: only versions above the pin');
      final pins = <String, String>{};
      for (final dir in (pub['directories'] as YamlList).cast<String>()) {
        final spec = loadYaml(
          File(p.join(root, dir.substring(1), 'pubspec.yaml'))
              .readAsStringSync(),
        ) as YamlMap;
        final pinned = (spec['dependencies'] as YamlMap?)?[name];
        if (pinned != null) pins[dir] = '$pinned';
      }
      expect(pins, isNotEmpty, reason: '$name is pinned nowhere');
      expect(pins.values.toSet(), {
        above!.group(1),
      }, reason: '$name: the ignore starts at the version pinned ($pins)');
    }
  });
}
