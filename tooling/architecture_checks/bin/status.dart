import 'dart:io';

import 'package:architecture_checks/app_syntax.dart';
import 'package:architecture_checks/rule_figures.dart';
import 'package:path/path.dart' as p;

/// The figures of docs/roadmap.md's 現況 table, measured rather than copied
/// by hand. Run from anywhere after the app's `flutter test --coverage`:
///
///     dart run tooling/architecture_checks/bin/status.dart
///
/// Prints a Markdown table, each figure with how it was measured, and
/// adds it to the run's summary on CI.
void main() {
  final root = p.normalize(
    p.join(p.dirname(Platform.script.toFilePath()), '..', '..', '..'),
  );
  final app = p.join(root, 'apps', 'expense_tracker');
  List<File> dart(String dir, {String end = '.dart'}) => [
    for (final f in Directory(p.join(app, dir)).listSync(recursive: true))
      if (f is File && f.path.endsWith(end)) f,
  ];

  final lib = dart('lib');
  final lines = lib.fold(0, (n, f) => n + f.readAsLinesSync().length);
  final tests = dart('test', end: '_test.dart').length;
  final units = appUnits(root);
  final casts = [for (final u in units.values) ...Casts().run(u)].length;
  final whole = wholeLedgerFiles(units).length;
  final ledger = ledgerFigures(root);
  final checks = p.join(root, 'tooling', 'architecture_checks');
  final uncovered = File(p.join(checks, 'uncovered.txt'))
      .readAsLinesSync()
      .where((l) => l.trim().isNotEmpty && !l.startsWith('#'))
      .length;

  final rows = [
    ('程式', '${lib.length} 個檔、${_digits(lines)} 行', 'lib 底下的 .dart'),
    ('測試檔', '$tests 個', 'test 底下的 *_test.dart'),
    (
      '行覆蓋率',
      _coverage(File(p.join(app, 'coverage', 'lcov.info'))),
      'flutter test --coverage 的 lcov；沒有測試載入的檔不在其中，看下一列',
    ),
    ('從未執行的類別與函式', '$uncovered 個', 'uncovered.txt，只准變少'),
    (
      '帳本（core/ledger）',
      '${ledger.files} 個檔、${_digits(ledger.lines)} 行，'
          '${ledger.flutter} 個用 Flutter',
      'ADR-0012 的量測；它的測試時間另以 ADR 寫的指令量',
    ),
    ('依賴整個 Ledger', '$whole 個檔', '功能裡提到 Ledger 的檔（語法樹；app/ 是組裝點，不算）'),
    ('轉成基本型別', '$casts 處', '`as Map`、`as String` 等（語法樹）'),
    (
      '長函式',
      '${baselineTotal(root, 'D3-function-length')} 個超過 80 行',
      '規則 D3 的基線（App、套件、模組的 lib；寫了例外的不算），只准變少',
    ),
    (
      '畫面裡的中文字串',
      '${baselineTotal(root, 'B9-text-literals')} 處',
      '規則 B9 的基線，只准變少',
    ),
    (
      '單一來源',
      [
        for (final MapEntry(:key, :value) in ownerStatuses(root).entries)
          '$key $value',
      ].join('、'),
      'tooling/rules/owners.yaml；scattered 只准變少（owners_test）',
    ),
  ];
  final table = StringBuffer()
    ..writeln('| 項目 | 數字 | 量法 |')
    ..writeln('| --- | --- | --- |');
  for (final (what, figure, how) in rows) {
    table.writeln('| $what | $figure | $how |');
  }
  stdout.write(table);
  final summary = Platform.environment['GITHUB_STEP_SUMMARY'];
  if (summary != null) {
    File(summary)
        .writeAsStringSync('### 現況\n\n$table\n', mode: FileMode.append);
  }
}

String _coverage(File lcov) {
  if (!lcov.existsSync()) return '（沒有 lcov）';
  var run = 0, all = 0;
  for (final line in lcov.readAsLinesSync()) {
    if (!line.startsWith('DA:')) continue;
    all++;
    if (!line.endsWith(',0')) run++;
  }
  return '${(run * 1000 ~/ all) / 10}%';
}

String _digits(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
