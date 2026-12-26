import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Every package: a test must say which failure it expects;
/// `throwsA(anything)` passes for a crash too (health check G1-15).
const strictPackages = [
  'apps/expense_tracker',
  'infrastructure/market',
  'infrastructure/storage',
  'infrastructure/vault',
  'packages/core',
  'packages/domain',
  'packages/kernel',
  'packages/ledger/entries',
  'packages/ledger/accounts',
  'modules/loans',
  'modules/reports',
  'modules/budgets',
  'modules/goals',
  'modules/recap',
  'modules/lottery',
  'modules/rates',
  'modules/captures',
  'modules/import_export',
  'modules/recurring',
  'modules/cards',
  'modules/investments',
  'packages/ledger/trade_costs',
  'packages/shell',
  'packages/design',
];

/// A matcher any failure meets, a crash among them; read across lines, so
/// a call split by the formatter is found too.
final _vague = RegExp(
  r'throwsA\(\s*(anything|isA<(Object|Exception|Error|dynamic)>\(\s*\)|'
  r'isException\b|isNotNull\b)|\bthrowsException\b',
);

/// The 1-based lines of [text] where a vague expectation of a failure
/// starts.
List<int> vagueLines(String text) => [
  for (final m in _vague.allMatches(text))
    '\n'.allMatches(text.substring(0, m.start)).length + 1,
];

void main() {
  test('tests in new packages name the failure they expect', () {
    final root = p.normalize(p.join(Directory.current.path, '..', '..'));
    final offenders = <String>[];
    for (final package in strictPackages) {
      final tests = Directory(p.join(root, package, 'test'));
      if (!tests.existsSync()) continue;
      for (final file in tests.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        for (final line in vagueLines(file.readAsStringSync())) {
          offenders.add('${p.relative(file.path, from: root)}:$line');
        }
      }
    }
    expect(offenders, isEmpty);
  });

  test('the check reads a matcher split over lines, and Error alike', () {
    expect(
      vagueLines(
        'expect(f, throwsA(\n  anything));\n'
        'expect(g, throwsA(isA<Error>()));\n'
        'expect(h, throwsException);\n'
        'expect(i, throwsA(isA<FormatException>()));\n'
        'expect(j, throwsA(isA<StateError>()));\n',
      ),
      [1, 3, 4],
    );
  });
}
