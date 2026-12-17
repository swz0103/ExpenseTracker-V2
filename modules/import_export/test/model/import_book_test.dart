import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/model/import_book.dart';

import '../support/fake_book.dart';

void main() {
  test('an invoice is in the book by its number, or as an invoice entry of '
      'its day, shop and amount', () {
    final day = DateTime.utc(2026, 10, 3);
    final book = FakeBook(
      entries: [
        Entry(
          id: 'i',
          date: day,
          type: EntryType.expense,
          amount: 268,
          account: 'cash',
          category: '飲食日常',
          merchant: '全聯',
          note: '鮮奶 AB00000001',
        ),
      ],
    );
    expect(book.holdsInvoice(day, 'AB00000001', shop: '', amount: 1), isTrue);
    expect(
      book.holdsInvoice(day, 'CD00000002', shop: '全聯', amount: 9),
      isFalse,
    );
  });
}
