import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/calc/month_entries.dart';

void main() {
  test('a month\'s entries are read by year and month', () {
    final asked = <(int, int)>[];
    final MonthEntries inMonth = (year, month) {
      asked.add((year, month));
      return const <Entry>[];
    };
    expect(inMonth(2026, 3), isEmpty);
    expect(asked, [(2026, 3)]);
  });
}
