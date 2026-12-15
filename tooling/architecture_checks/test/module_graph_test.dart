import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// docs/architecture.md's module graph is the pubspecs' path
/// dependencies, edge for edge (R138-4: two packages and sixteen arrows
/// were missing while the page said every rule was held by a test).
/// A node's label opens with its folder; an arrow is a dependency.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  final doc = File(p.join(root, 'docs', 'architecture.md')).readAsStringSync();

  test('the module graph has every package and every dependency', () {
    final graph = moduleGraph(doc);
    final packages = pubspecFolders(root);
    expect(
      graph.nodes.toSet().difference(packages),
      isEmpty,
      reason: 'a node names no package',
    );
    expect(
      packages.difference(graph.nodes.toSet()),
      isEmpty,
      reason: 'draw the package in the module graph',
    );
    final real = {
      for (final package in packages)
        for (final dep in pathDependencies(root, package)) '$package -> $dep',
    };
    expect(
      real.difference(graph.edges),
      isEmpty,
      reason: 'the dependency is missing from the graph',
    );
    expect(
      graph.edges.difference(real),
      isEmpty,
      reason: 'the graph draws a dependency no pubspec has',
    );
  });

  test('the reading sees a missing arrow and a missing node', () {
    const text = '''
```mermaid
flowchart TB
  a["packages/a<br/>A"]
  b["packages/b<br/>B"]
  a --> b & c
  b --> c --> a
```
''';
    final graph = moduleGraph(text);
    expect(graph.nodes, ['packages/a', 'packages/b']);
    expect(graph.edges, {
      'packages/a -> packages/b',
      'packages/a -> c',
      'packages/b -> c',
      'c -> packages/a',
    });
  });
}

/// The first mermaid block of [text]: the folders of its nodes, and its
/// arrows as `from -> to` folders (an unknown id stays an id, so a
/// misspelt one fails the comparison).
({List<String> nodes, Set<String> edges}) moduleGraph(String text) {
  final block = RegExp(r'```mermaid\n([\s\S]*?)```').firstMatch(text)![1]!;
  final folders = <String, String>{
    for (final m in RegExp(
      r'^\s*(\w+)\["([^"<]+)',
      multiLine: true,
    ).allMatches(block))
      m[1]!: m[2]!.trim(),
  };
  String folder(String id) => folders[id.trim()] ?? id.trim();
  final edges = <String>{};
  for (final line in block.split('\n')) {
    final steps = line.split('-->');
    for (var i = 0; i + 1 < steps.length; i++) {
      for (final to in steps[i + 1].split('&')) {
        for (final from in steps[i].split('&')) {
          edges.add('${folder(from)} -> ${folder(to)}');
        }
      }
    }
  }
  return (nodes: folders.values.toList(), edges: edges);
}

/// Every package folder of the app, packages/, infrastructure/ and
/// modules/, from the repository's root.
Set<String> pubspecFolders(String root) => {
  'apps/expense_tracker',
  for (final dir in ['packages', 'infrastructure', 'modules'])
    for (final f in Directory(p.join(root, dir)).listSync(recursive: true))
      if (f is File &&
          p.basename(f.path) == 'pubspec.yaml' &&
          !f.path.contains('${p.separator}.dart_tool${p.separator}') &&
          !f.path.contains('${p.separator}build${p.separator}'))
        _rel(root, p.dirname(f.path)),
};

/// The path dependencies (normal and dev) of [package], as folders.
Set<String> pathDependencies(String root, String package) {
  final yaml = loadYaml(
    File(p.join(root, package, 'pubspec.yaml')).readAsStringSync(),
  ) as YamlMap;
  return {
    for (final section in ['dependencies', 'dev_dependencies'])
      if (yaml[section] case final YamlMap map)
        for (final value in map.values)
          if (value case {'path': final String path})
            _rel(root, p.normalize(p.join(root, package, path))),
  };
}

String _rel(String root, String path) =>
    p.relative(path, from: root).replaceAll(r'\', '/');
