import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import.dart';
import 'package:ledger_import_export/src/model/import_reads.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

void main() {
  test('addImport adds the entries with the accounts and categories they '
      'bring as one change, and its undo takes it back', () {
    final book = FakeBook();
    final reads = FakeReads(book);
    final entry = Entry(
      id: 'e',
      date: DateTime.utc(2026, 10, 1),
      type: EntryType.expense,
      amount: 5,
      account: 'new',
      category: '新的分類',
    );
    final undo = addImport(
      reads,
      Import(
        [entry],
        0,
        accounts: [const Account('new', '新的帳戶', AccountKind.cash, 0)],
        categories: [Category('新的分類', 'other', 1)],
      ),
    );
    expect(book.entries, [entry]);
    expect(reads.added, ['新的帳戶', '新的分類']);
    undo();
    expect(book.entries, isEmpty);
  });
}
