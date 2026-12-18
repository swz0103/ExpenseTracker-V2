import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new book in the preview is empty, as on a new phone', () {
    final book = emptyLedger();
    expect(book.entries.all, isEmpty);
    expect(book.holdings.every, isEmpty);
    expect(book.recurring.all, isEmpty);
    expect(book.accounts.all.map((a) => a.name), ['現金', '銀行帳戶']);
    expect(book.categories.all, isNotEmpty);
    // Not the made-up book, which is full.
    expect(demoLedger().entries.all, isNotEmpty);
  });
}
