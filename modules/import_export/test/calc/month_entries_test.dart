import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/month_entries.dart';

void main() {
  test('a month\'s entries are read by year and month', () {
    final asked = <(int, int)>[];
    Iterable<Entry> inMonth(int year, int month) {
      asked.add((year, month));
      return const <Entry>[];
    }

    final MonthEntries read = inMonth;
    expect(read(2026, 3), isEmpty);
    expect(asked, [(2026, 3)]);
  });
}
