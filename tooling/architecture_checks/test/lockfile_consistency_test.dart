import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// Each package keeps its own lockfile, so a shared dependency could drift
/// to different versions without anyone noticing (code audit M-03). Every
/// Dart package must lock the same version of each hosted package. The
/// Flutter app and the Flutter packages (packages/shell, packages/design, modules/loans) are left out: the
/// Flutter SDK pins their versions.
void main() {
  test('every lockfile pins the same version of a shared package', () {
    final root = p.normalize(p.join(Directory.current.path, '..', '..'));
    final versions = <String, Map<String, List<String>>>{};
    var checked = 0;
    // Packages sit one level down, or two under a grouping folder such as
    // packages/ledger.
    final dirs = [
      for (final top in ['packages', 'modules', 'infrastructure', 'tooling'])
        for (final dir in Directory(p.join(root, top)).listSync())
          if (dir is Directory) ...[
            dir,
            if (!File(p.join(dir.path, 'pubspec.yaml')).existsSync())
              ...dir.listSync().whereType<Directory>(),
          ],
    ];
    for (final dir in dirs) {
      final lock = File(p.join(dir.path, 'pubspec.lock'));
      if (!lock.existsSync()) continue;
      final pubspec = File(p.join(dir.path, 'pubspec.yaml'));
      if (pubspec.readAsStringSync().contains('sdk: flutter')) continue;
      checked++;
      final name = p.relative(dir.path, from: root);
      final yaml = loadYaml(lock.readAsStringSync()) as YamlMap;
      final packages = yaml['packages'] as YamlMap;
      for (final entry in packages.entries) {
        final info = entry.value as YamlMap;
        if (info['source'] != 'hosted') continue;
        final package = entry.key as String;
        final version = info['version'] as String;
        final byVersion = versions[package] ??= {};
        (byVersion[version] ??= []).add(name);
      }
    }
    expect(checked, greaterThanOrEqualTo(6));
    final drifted = {
      for (final MapEntry(key: package, value: byVersion) in versions.entries)
        if (byVersion.length > 1) package: byVersion,
    };
    expect(drifted, isEmpty, reason: 'Align these versions: $drifted');
  });
}
