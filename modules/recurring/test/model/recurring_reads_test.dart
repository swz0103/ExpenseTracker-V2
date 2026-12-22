import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/recurring.dart';
import 'package:ledger_recurring/src/model/recurring_reads.dart';

import '../support/fake_reads.dart';

/// The reads are an interface the app implements over its ledger; this
/// checks the test's stand-in keeps to what the pages expect of it.
void main() {
  final rent = Recurring(
    id: 'rent',
    name: '房租',
    amount: 12000,
    day: 5,
    account: 'bank',
    category: 'home',
    start: DateTime.utc(2026, 1, 5),
  );

  test('a book of items: what is due, what is next, and the changes', () {
    final RecurringBook book = FakeBook([rent]);
    expect(book.due, [rent]);
    expect(book.upcoming, isEmpty);
    // Come and not booked, so still the one to book.
    expect(book.nextDate(rent), DateTime.utc(2026, 10, 5));
    expect(book.booking(rent).date, DateTime.utc(2026, 10, 20));
    expect(book.accountOf('usd').currency, 'USD');
    expect(book.iconOf('home'), 'home');
    book.skip(rent, DateTime.utc(2026, 10, 5));
    expect(book.items.single.skipped, {DateTime.utc(2026, 10, 5)});
    expect(book.due, isEmpty);
    expect(book.nextDate(book.items.single), DateTime.utc(2026, 11, 5));
    book.unskip(rent, DateTime.utc(2026, 10, 5));
    expect(book.items.single.skipped, isEmpty);
  });
}
