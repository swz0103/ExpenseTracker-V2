import 'dart:io';

import 'package:architecture_checks/rule_figures.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('rule_figures');
    final rules = Directory(p.join(root.path, 'tooling', 'rules'))
      ..createSync(recursive: true);
    File(p.join(rules.path, 'baseline.json')).writeAsStringSync('''
{
  "D3-function-length": {"a.dart": 2, "b.dart": 3},
  "B9-text-literals": {"c.dart": 7},
  "B3-clock": {}
}
''');
    File(p.join(rules.path, 'owners.yaml')).writeAsStringSync('''
items:
  - id: a
    status: owned
  - id: b
    status: scattered
  - id: c
    status: scattered
  - id: d
    status: planned
''');
  });

  tearDown(() => root.deleteSync(recursive: true));

  test("a rule's baseline is summed over its files", () {
    expect(baselineTotal(root.path, 'D3-function-length'), 5);
    expect(baselineTotal(root.path, 'B9-text-literals'), 7);
    expect(baselineTotal(root.path, 'B3-clock'), 0);
    expect(baselineTotal(root.path, 'Z9-none'), 0);
  });

  test('the single sources are counted by status', () {
    expect(ownerStatuses(root.path), {
      'owned': 1,
      'scattered': 2,
      'planned': 1,
    });
  });

  test("ADR-0012's figures of the app's ledger: its files, lines and "
      'those that use Flutter (review 158, R158-10)', () {
    final ledger = Directory(
      p.join(
        root.path,
        'apps',
        'expense_tracker',
        'lib',
        'src',
        'core',
        'ledger',
      ),
    );
    Directory(p.join(ledger.path, 'journal')).createSync(recursive: true);
    File(p.join(ledger.path, 'ledger.dart')).writeAsStringSync(
      "import 'package:flutter/foundation.dart';\n\nclass Ledger {}\n",
    );
    File(p.join(ledger.path, 'journal', 'book.dart')).writeAsStringSync(
      '// package:flutter/ in a comment is not a use\nclass Book {}\n',
    );
    File(p.join(ledger.path, 'notes.txt')).writeAsStringSync('a\nb\n');
    expect(ledgerFigures(root.path), (files: 2, lines: 5, flutter: 1));
  });

  test("the repository's own files read", () {
    final repo = p.normalize(p.join(Directory.current.path, '..', '..'));
    expect(baselineTotal(repo, 'D3-function-length'), greaterThan(0));
    expect(ownerStatuses(repo).keys, containsAll(['owned', 'scattered']));
    expect(ledgerFigures(repo).files, greaterThan(0));
  });
}
