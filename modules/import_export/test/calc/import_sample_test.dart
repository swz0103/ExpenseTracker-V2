import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

/// The table 匯入 CSV shows as an example is one it reads whole.
void main() {
  test('the example of a CSV reads with no line left out', () {
    final found = importCsv(
      FakeBook(),
      [
        ImportPageWords.csvColumns,
        for (final line in ImportPageWords.csvLines)
          [for (final cell in line) '"$cell"'],
      ].map((line) => line.join(',')).join('\n'),
      fallback: 'cash',
    );
    expect(found.problems, isEmpty);
    expect(
      [for (final e in found.entries) (e.type, e.amount)],
      [(EntryType.expense, 268), (EntryType.income, 5000)],
    );
  });
}
