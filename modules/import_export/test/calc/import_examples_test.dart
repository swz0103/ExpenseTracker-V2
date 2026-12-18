import 'package:domain/data_exchange.dart' show ExchangeColumn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_examples.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// Review 121, R121-2: a line of a file, or an entry of the book, as a
// question about an account shows it.

void main() {
  test('a line: its day, amount and what; of its receiving end, what '
      'it received', () {
    final cells = {
      ExchangeColumn.date: '2026-10-03',
      ExchangeColumn.amount: '3200',
      ExchangeColumn.received: 'USD 100.00',
      ExchangeColumn.into: '國泰',
    };
    String cell(ExchangeColumn c) => cells[c] ?? '';
    expect(lineExampleOf(cell, into: false), (
      day: '2026-10-03',
      amount: '3200',
      what: ImportPageWords.transferTo('國泰'),
    ));
    expect(lineExampleOf(cell, into: true).amount, 'USD 100.00');
  });

  test('the latest entry of the book naming each account, of either end', () {
    final book = FakeBook(
      accounts: [
        Account('a', '現金', AccountKind.cash, 0),
        Account('b', '國泰', AccountKind.bank, 0, currency: 'USD'),
      ],
      entries: [
        Entry(
          id: 'e1',
          date: DateTime.utc(2026, 9, 1),
          type: EntryType.expense,
          amount: 100,
          account: 'a',
          category: '飲食日常',
        ),
        Entry(
          id: 'e2',
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.transfer,
          amount: 3200,
          account: 'a',
          to: 'b',
          received: 10000,
        ),
      ],
    );
    final found = latestExamplesOf(book, {'a', 'b'});
    expect(found['a']!.day, '2026-10-02');
    expect(found['a']!.what, ImportPageWords.transferTo('國泰'));
    expect(found['b']!.amount, startsWith('USD'));
    expect(latestExamplesOf(book, {}), isEmpty);
  });
}
