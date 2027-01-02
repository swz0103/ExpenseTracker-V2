import 'dart:io';

import 'package:architecture_checks/built_in_tables.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The tables written into the app (tax rates, splits, days off) are right
/// only as of the day someone held them against their source. Each says that
/// day in its file, and the day to look again; built_in_tables_guard_test
/// reads them every night.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));

  test('a table is due from the day of its next check', () {
    final [table] = tablesIn(
      'a.dart',
      '// The rates.\n// Last checked: 2027-01-02. Next check: 2027-07-01.\n',
    );
    expect(table.checked, DateTime.utc(2027, 1, 2));
    expect(table.next, DateTime.utc(2027, 7));
    expect(table.dueOn(DateTime.utc(2027, 6, 30)), isFalse);
    expect(table.dueOn(DateTime.utc(2027, 7)), isTrue);
    expect('$table', 'a.dart: last checked 2027-01-02, again from 2027-07-01');
  });

  test('a file may hold two, and days written another way are not read as '
      'none', () {
    expect(
      tablesIn(
        'a.dart',
        '/// Last checked: 2027-01-01. Next check: 2027-04-01.\n'
            '/// Last checked: 2027-01-02. Next check: 2027-04-01.\n',
      ),
      hasLength(2),
    );
    expect(tablesIn('a.dart', '// Nothing is checked here.\n'), isEmpty);
    for (final wrong in [
      '// Last checked: 2027-01-02.',
      '// Last checked: 2027-1-2. Next check: 2027-07-01.',
      '// Last checked: 2027-02-30. Next check: 2027-07-01.',
      // Checked again before it was checked.
      '// Last checked: 2027-07-01. Next check: 2027-01-02.',
    ]) {
      expect(
        () => tablesIn('a.dart', wrong),
        throwsFormatException,
        reason: wrong,
      );
    }
  });

  test('every table says when it was checked, and is looked at again within '
      'a year', () {
    final tables = builtInTables(root);
    expect(
      {for (final table in tables) table.path},
      {
        // What an ETF's distribution says of the health premium.
        'apps/expense_tracker/lib/src/core/ledger/trading.dart',
        // The invoice lottery's prizes, tax and stamp duty.
        'modules/lottery/lib/src/calc/winning_numbers.dart',
        // The offices' days off.
        'packages/core/lib/time/holidays/taiwan_calendar_data.dart',
        // Splits of ETFs, and changes of par value.
        'packages/domain/lib/src/investments/taiwan_splits.dart',
        // The broker's full fee.
        'packages/ledger/trade_costs/lib/calc/charges.dart',
        // What a code is, for its tax and its currency.
        'packages/ledger/trade_costs/lib/rules/instruments.dart',
        // The exchanges' days off.
        'packages/ledger/trade_costs/lib/rules/taiwan_market_days.dart',
        // Securities tax and the health premium.
        'packages/ledger/trade_costs/lib/rules/taiwan_rates.dart',
      },
    );
    for (final table in tables) {
      expect(
        table.next.difference(table.checked).inDays,
        lessThanOrEqualTo(366),
        reason: '$table',
      );
    }
  });

  test('what was taken from a source on a day says when to look again', () {
    final dated = {for (final table in builtInTables(root)) table.path};
    expect([
      for (final file in libraryFiles(root))
        if (namesRetrieval(file.readAsStringSync()))
          p.split(p.relative(file.path, from: root)).join('/'),
    ], everyElement(isIn(dated)));
  });

  test('a day of retrieval is found however it is written', () {
    expect(namesRetrieval('// Retrieved: 2027-01-02.'), isTrue);
    expect(namesRetrieval('/// Sources, retrieved\n/// 2027-01-02: x'), isTrue);
    expect(namesRetrieval('/// The row retrieved by its id.'), isFalse);
  });

  test('the night runs every package with a check against the date', () {
    final workflow = loadYaml(
      File(p.join(root, '.github', 'workflows', 'mutation.yml'))
          .readAsStringSync(),
    ) as YamlMap;
    final steps = ((workflow['jobs'] as YamlMap)['tables'] as YamlMap)['steps'];
    final runs = [
      for (final step in steps as YamlList) '${(step as YamlMap)['run'] ?? ''}',
    ].join('\n');
    final packages = [
      for (final package in packagesOf(root))
        if (File(p.join(root, package, 'dart_test.yaml')) case final tags
            when tags.existsSync() &&
                tags.readAsStringSync().contains('\n  calendar:'))
          package,
    ];
    expect(packages, hasLength(3));
    for (final package in packages) {
      expect(runs, contains(package));
    }
  });
}
