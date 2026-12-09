/// Review 73 #3a-c, as regression tests: Recurring.byHand when a linked
/// hand entry is deleted, put back, unlinked or its day booked again.
library;

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const accounts = [Account('bank', '銀行', AccountKind.bank, 500000)];
  final cats = [Category('娛樂', 'fun', 0xFF5B8DB0)];
  final oct5 = DateTime.utc(2026, 10, 5);
  final nov5 = DateTime.utc(2026, 11, 5);
  final nov12 = DateTime.utc(2026, 11, 12);

  Entry hand(String id, DateTime d, {String? recurring, int amount = 390}) =>
      Entry(
        id: id,
        date: d,
        type: EntryType.expense,
        amount: amount,
        account: 'bank',
        category: '娛樂',
        recurring: recurring,
      );

  Ledger book(Recurring r, List<Entry> e) => Ledger(
    today: DateTime.utc(2026, 11, 20),
    accounts: accounts,
    categories: cats,
    entries: e,
    holdings: const [],
    budgets: const [],
    recurring: [r],
  );

  final monthly = Recurring(
    id: 'netflix',
    name: 'netflix',
    amount: 390,
    day: 5,
    account: 'bank',
    category: '娛樂',
    auto: true,
    start: DateTime.utc(2026, 1, 1),
    firstDue: DateTime.utc(2026, 10),
  );

  int on(Ledger l, DateTime d) => [
    for (final e in l.entries.all)
      if (e.date == d && e.recurring == 'netflix') e,
  ].length;

  test('R73-3a: a linked hand entry deleted, its day booked again, then '
      'put back from the trash: one booking of the day', () {
    final l = book(monthly, [
      hand('b10', oct5, recurring: 'netflix'),
      hand('h', nov5),
    ]);
    l.recurringCommands.bookDue();
    expect(l.entries.byId('h')!.recurring, 'netflix');
    l.entryCommands.remove('h');
    expect(l.recurringCommands.bookDue().booked, 1); // reopened, auto
    final t = l.trash.all.singleWhere((t) => t.entry.id == 'h');
    expect(l.entryCommands.restoreTrashed(t), isTrue);
    printOnFailure('bookings on 11/5: ${on(l, nov5)}');
    expect(on(l, nov5), 1);
  });

  test('R73-3b: a weekly item: deleting and putting back the linked hand '
      'entry does not unskip another day of the month', () {
    final weekly = Recurring(
      id: 'netflix',
      name: 'netflix',
      amount: 390,
      day: 5,
      unit: RepeatUnit.week,
      account: 'bank',
      category: '娛樂',
      auto: true,
      start: DateTime.utc(2026, 1, 1), // a Thursday, as 11/5
      firstDue: nov5,
      skipped: {nov12},
    );
    final l = book(weekly, [hand('h', nov5)]);
    l.recurringCommands.bookDue();
    expect(l.entries.byId('h')!.recurring, 'netflix');
    expect(l.recurring.all.single.byHand, {nov5});
    l.entryCommands.remove('h');
    final t = l.trash.all.singleWhere((t) => t.entry.id == 'h');
    expect(l.entryCommands.restoreTrashed(t), isTrue);
    printOnFailure('skipped now ${l.recurring.all.single.skipped}');
    expect(l.recurring.all.single.skipped, contains(nov12));
    expect(on(l, nov12), 0);
    l.recurringCommands.bookDue();
    printOnFailure('bookings on 11/12: ${on(l, nov12)}');
    expect(on(l, nov12), 0);
  });

  test('R73-3c: a byHand day left behind after the link is dropped makes a '
      'later deletion of the auto booking come back', () {
    final l = book(monthly, [
      hand('b10', oct5, recurring: 'netflix'),
      hand('h', nov5),
    ]);
    l.recurringCommands.bookDue();
    // Written over with no link: the day is let go (reopen: false).
    l.entryCommands.save([hand('h', nov5, amount: 430)], replacing: ['h']);
    final item = l.recurring.all.single;
    printOnFailure('skipped ${item.skipped}, byHand ${item.byHand}');
    // 恢復 brings the day back; the item books it itself.
    l.recurringCommands.unskip(item, nov5);
    expect(l.recurringCommands.bookDue().booked, 1);
    final booking = l.entries.all.singleWhere(
      (e) => e.date == nov5 && e.recurring == 'netflix',
    );
    l.entryCommands.remove(booking.id);
    // Its own booking deleted: the day is let go, not booked again.
    final again = l.recurringCommands.bookDue().booked;
    printOnFailure(
      'booked again: $again; byHand ${l.recurring.all.single.byHand}',
    );
    expect(again, 0);
  });
}
