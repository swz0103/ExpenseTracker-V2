import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/features/recurring/model/recurring_form.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../baseline/baseline_ledger.dart';

/// Review 50 (findings 1, 2 and 5; probes P1, P5, P6): a recurring
/// booking edited in the composer, wholly lent, made a transfer or moved
/// across a month's edge, is never booked twice nor leaves a period
/// unbooked.
void main() {
  DateTime d(int y, int m, int dd) => DateTime.utc(y, m, dd);

  const netflix = Recurring(
    id: 'nf',
    name: 'Netflix',
    amount: 390,
    day: 15,
    account: 'bank',
    category: '訂閱',
    auto: true,
  );

  Ledger recurringBook() => ledgerOf(
    today: d(2026, 11, 25),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 100000),
      Account('amy', 'Amy', AccountKind.receivable, 0),
    ],
    categories: [Category('訂閱', 'sub', 0xFF5C9A83)],
    recurring: [netflix],
  );

  test('P1: a booking edited into 代墊 wholly lets its day go; it is not '
      'booked again', () {
    final ledger = recurringBook();
    expect(ledger.recurringCommands.bookDue().booked, 1);
    final booking = ledger.entries.all.single;
    final form = ComposeForm(ledger, type: EntryType.expense, editing: booking)
      ..lendTo(['amy'])
      ..setLent(0, 390);
    expect(form.own, 0);
    ledger.entryCommands.save(form.buildAll(), replacing: form.openedIds);
    final item = ledger.recurring.byId('nf')!;
    expect(item.skipped, {d(2026, 11, 15)});
    expect(ledger.recurringService.pendingDate(item), isNull);
    expect(ledger.recurringCommands.bookDue().booked, 0);
    // Only the 390 lent to Amy: no spending of 390 booked again.
    expect(
      [for (final e in ledger.entries.all) (e.type, e.amount)],
      [(EntryType.transfer, 390)],
    );
  });

  test('P1b: a purchase with a refund cannot be edited away wholly; the '
      'refund keeps its purchase', () {
    final ledger = ledgerOf(
      today: d(2026, 11, 25),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('amy', 'Amy', AccountKind.receivable, 0),
      ],
      categories: [Category('飲食', 'food', 0xFF5C9A83)],
      entries: [
        entryOf(
          'p',
          d(2026, 11, 3),
          EntryType.expense,
          1000,
          'bank',
          category: '飲食',
        ),
      ],
    );
    final refund = ComposeForm(
      ledger,
      type: EntryType.income,
      refunded: ledger.entries.byId('p'),
    )..setAmount(400);
    ledger.entryCommands.save([refund.build()]);
    final form =
        ComposeForm(
            ledger,
            type: EntryType.expense,
            editing: ledger.entries.byId('p'),
          )
          ..lendTo(['amy'])
          ..setLent(0, 1000);
    expect(
      () =>
          ledger.entryCommands.save(form.buildAll(), replacing: form.openedIds),
      throwsA(isA<RecordRefused>()),
    );
    expect(ledger.entries.byId('p'), isNotNull);
    expect(ledger.integrityService.problems(), isEmpty);
  });

  test('P5: a booking switched to a transfer books the item no more, and '
      'its day is let go', () {
    final ledger = recurringBook();
    ledger.recurringCommands.bookDue();
    final booking = ledger.entries.all.single;
    final form = ComposeForm(ledger, type: EntryType.expense, editing: booking)
      ..switchTo(ComposeMode.transfer)
      ..account = 'bank'
      ..to = 'amy';
    form.setAmount(390);
    final made = form.build();
    expect((made.type, made.recurring), (EntryType.transfer, null));
    ledger.entryCommands.save([made], replacing: form.openedIds);
    expect(ledger.recurring.byId('nf')!.skipped, {d(2026, 11, 15)});
    expect(ledger.recurringCommands.bookDue().booked, 0);
    // Kept spending, the link stays.
    final again = recurringBook()..recurringCommands.bookDue();
    final kept = ComposeForm(
      again,
      type: EntryType.expense,
      editing: again.entries.all.single,
    )..setAmount(400);
    expect(kept.build().recurring, 'nf');
  });

  group('P6: the first booking moved across a month edge', () {
    Recurring rent(int day) => Recurring(
      id: 'r',
      name: '房租',
      amount: 1000,
      day: day,
      account: 'bank',
      category: '居家',
      auto: true,
    );

    /// Books [due]'s day on [first], moves that booking to [moveTo], and
    /// opens the book on [later]: the days booked then.
    List<DateTime> moved(
      int due,
      DateTime first,
      DateTime moveTo,
      DateTime later,
    ) {
      var now = first;
      final ledger = ledgerOf(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
        categories: [Category('居家', 'home', 0xFF5C9A83)],
        recurring: [rent(due)],
      );
      expect(ledger.recurringCommands.bookDue().booked, 1);
      // The first month is kept with the item as it is booked.
      expect(
        ledger.recurring.byId('r')!.firstDue,
        DateTime.utc(first.year, first.month),
      );
      final form = ComposeForm(
        ledger,
        type: EntryType.expense,
        editing: ledger.entries.all.single,
      )..date = moveTo;
      ledger.entryCommands.save(form.buildAll(), replacing: form.openedIds);
      now = later;
      ledger.checkDay();
      ledger.recurringCommands.bookDue();
      return [for (final e in ledger.entries.all) e.date]..sort();
    }

    test('FIX-R51: booked on 3/1 for 3/23, moved to 2/28: the first month '
        'moves back and the booking settles February\'s day', () {
      var now = d(2026, 3, 1);
      final ledger = ledgerOf(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
        categories: [Category('居家', 'home', 0xFF5C9A83)],
        recurring: [rent(23)],
      );
      ledger.entryCommands.add(
        Entry(
          id: 'paid',
          date: d(2026, 3, 1),
          type: EntryType.expense,
          amount: 1000,
          account: 'bank',
          category: '居家',
          recurring: 'r',
        ),
      );
      expect(ledger.recurring.byId('r')!.firstDue, d(2026, 3, 1));
      expect(
        ledger.recurringService.dueDayOf(ledger.entries.byId('paid')!),
        d(2026, 3, 23),
      );
      final form = ComposeForm(
        ledger,
        type: EntryType.expense,
        editing: ledger.entries.byId('paid')!,
      )..date = d(2026, 2, 28);
      ledger.entryCommands.save(form.buildAll(), replacing: form.openedIds);
      expect(ledger.recurring.byId('r')!.firstMonth, d(2026, 2, 1));
      // The first month the booking was for is kept (FIX-R53).
      expect(ledger.recurring.byId('r')!.firstDue, d(2026, 3, 1));
      expect(
        ledger.recurringService.dueDayOf(ledger.entries.byId('paid')!),
        d(2026, 2, 23),
      );
      // March's day is still asked for, and booked on its day.
      now = d(2026, 3, 23);
      ledger.checkDay();
      expect(ledger.recurringCommands.bookDue().booked, 1);
      expect([for (final e in ledger.entries.all) e.date]..sort(), [
        d(2026, 2, 28),
        d(2026, 3, 23),
      ]);
    });

    test('R80-P3: moved to 2/28 and back to 3/1, February is not asked '
        'for and March is not booked twice', () {
      var now = d(2026, 3, 1);
      final ledger = ledgerOf(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
        categories: [Category('居家', 'home', 0xFF5C9A83)],
        recurring: [rent(23)],
      );
      Entry paidOn(DateTime day) => Entry(
        id: 'paid',
        date: day,
        type: EntryType.expense,
        amount: 1000,
        account: 'bank',
        category: '居家',
        recurring: 'r',
      );
      ledger.entryCommands.add(paidOn(d(2026, 3, 1)));
      ledger.entryCommands.save([paidOn(d(2026, 2, 28))], replacing: ['paid']);
      expect(ledger.recurring.byId('r')!.firstMonth, d(2026, 2, 1));
      ledger.entryCommands.save([paidOn(d(2026, 3, 1))], replacing: ['paid']);
      final item = ledger.recurring.byId('r')!;
      expect(item.movedBack, isNull);
      expect(item.firstMonth, d(2026, 3, 1));
      expect(
        ledger.recurringService.dueDayOf(ledger.entries.byId('paid')!),
        d(2026, 3, 23),
      );
      now = d(2026, 3, 23);
      ledger.checkDay();
      expect(ledger.recurringCommands.bookDue().booked, 0);
      expect([for (final e in ledger.entries.all) e.date], [d(2026, 3, 1)]);
      // Kept and read back whole.
      final json = recurringToJson(item.copyWith(movedBack: d(2026, 2, 1)));
      expect(json['movedBack'], '2026-02-01');
      expect(recurringFromJson(json).movedBack, d(2026, 2, 1));
      expect(recurringToJson(item).containsKey('movedBack'), isFalse);
    });

    test('R83-1: moved to 2/28, then the item renamed: March is still '
        'booked on 3/25', () {
      var now = d(2026, 3, 1);
      final ledger = ledgerOf(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
        categories: [Category('居家', 'home', 0xFF5C9A83)],
        recurring: [rent(23)],
      );
      Entry paidOn(DateTime day) => Entry(
        id: 'paid',
        date: day,
        type: EntryType.expense,
        amount: 1000,
        account: 'bank',
        category: '居家',
        recurring: 'r',
      );
      ledger.entryCommands.add(paidOn(d(2026, 3, 1)));
      ledger.entryCommands.save([paidOn(d(2026, 2, 28))], replacing: ['paid']);
      final form = RecurringForm(ledger, old: ledger.recurring.byId('r'))
        ..name = '房租（新）';
      ledger.recurringCommands.saveRecurring(form.build());
      expect(ledger.recurring.byId('r')!.movedBack, d(2026, 2, 1));
      now = d(2026, 3, 25);
      ledger.checkDay();
      expect(ledger.recurringCommands.bookDue().booked, 1);
      expect([for (final e in ledger.entries.all) e.date]..sort(), [
        d(2026, 2, 28),
        d(2026, 3, 23),
      ]);
    });

    test('11/1 charged a day early, 10/31: November is not booked again', () {
      expect(moved(1, d(2026, 11, 1), d(2026, 10, 31), d(2026, 11, 25)), [
        d(2026, 10, 31),
      ]);
    });

    test('11/30 slipped to 12/1: December is still booked on 12/30', () {
      expect(moved(30, d(2026, 11, 30), d(2026, 12, 1), d(2026, 12, 31)), [
        d(2026, 12, 1),
        d(2026, 12, 30),
      ]);
    });
  });

  test('firstDue reads back whole; book step 7 gives it from the earliest '
      'booking', () {
    final item = netflix.copyWith(firstDue: d(2026, 10, 1));
    final json = recurringToJson(item);
    expect(json['firstDue'], '2026-10-01');
    expect(recurringFromJson(json).firstDue, d(2026, 10, 1));
    expect(recurringToJson(netflix).containsKey('firstDue'), isFalse);
  });
}
