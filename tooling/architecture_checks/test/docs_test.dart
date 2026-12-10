import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The decision records stay findable (docs/README.md says this test
/// checks it): each ADR is on the README's table, each row names one
/// that is there, and the links between the documents lead somewhere
/// (ARC-01: the journal's decisions were only in numbers no file held).
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  final docs = p.join(root, 'docs');
  final readme = File(p.join(docs, 'README.md')).readAsStringSync();
  final adrs = [
    for (final f in Directory(p.join(docs, 'adr')).listSync())
      if (f is File && f.path.endsWith('.md')) p.basename(f.path),
  ]..sort();

  test('every ADR is on the README table, and every row is an ADR', () {
    final rows = [
      for (final m in RegExp(
        r'^\| \[\d{4}\]\(adr/([^)]+)\)',
        multiLine: true,
      ).allMatches(readme))
        m[1]!,
    ];
    expect(adrs, isNotEmpty);
    expect(rows.toSet(), adrs.toSet());
    expect(rows, hasLength(rows.toSet().length));
  });

  test('each ADR says its state on its second line', () {
    for (final name in adrs) {
      final lines = File(p.join(docs, 'adr', name)).readAsLinesSync();
      expect(lines.first, startsWith('# ADR-${name.substring(0, 4)}'));
      expect(lines.skip(1).take(3).join('\n'), contains('- 狀態：'));
    }
  });

  test('the links between the documents lead to files that are there', () {
    final broken = <String>[];
    final link = RegExp(r'\]\(([^)#\s]+)(#[^)]*)?\)');
    for (final f in [
      ...Directory(docs).listSync(),
      ...Directory(p.join(docs, 'adr')).listSync(),
    ]) {
      if (f is! File || !f.path.endsWith('.md')) continue;
      for (final m in link.allMatches(f.readAsStringSync())) {
        final target = m[1]!;
        if (target.contains('://') || target.startsWith('mailto:')) continue;
        final path = p.normalize(p.join(p.dirname(f.path), target));
        if (!File(path).existsSync() && !Directory(path).existsSync()) {
          broken.add('${p.relative(f.path, from: root)} -> $target');
        }
      }
    }
    expect(broken, isEmpty);
  });
}
