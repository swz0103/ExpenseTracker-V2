import 'package:expense_tracker/src/app/ledger_recurring.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/calc/recurring_schedule.dart';
import 'package:ledger_recurring/calc/recurring_totals.dart';

/// Review 90: the first month an item is asked for from does not roll
/// forward with today (R90-1), nor jump ahead with a first booking written
/// ahead (R90-3).
void main() {
  late DateTime now;
  Ledger book({List<Recurring> recurring = const []}) => Ledger(
    today: now,
    clock: () => now,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
    categories: [Category('居家', 'home', 0xFF5B8DB0)],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: recurring,
  );
  DateTime day(int y, int m, int d) => DateTime.utc(y, m, d);

  int toCome(Ledger l, int year, int month) => RecurringTotals(
    LedgerRecurring(l),
    today: l.today,
  ).toCome(monthPlan(LedgerRecurring(l), year, month));

  group('R90-1: an item never booked keeps its first period', () {
    final gym = Recurring(
      id: 'gym',
      name: '健身房',
      amount: 800,
      day: 15,
      account: 'bank',
      category: '居家',
      auto: true,
      start: DateTime.utc(2026, 10, 1),
    );

    test('saved on 10/1, not opened until 11/2: 10/15 is still asked for, '
        '「10 月要扣」 is 800, and the automatic booking books it', () {
      now = day(2026, 10, 1);
      final l = book();
      l.recurringCommands.saveRecurring(gym);
      expect(l.recurring.all.single.firstDue, day(2026, 10, 1));
      now = day(2026, 11, 2);
      l.checkDay();
      final item = l.recurring.all.single;
      expect(l.recurringService.pendingDate(item), day(2026, 10, 15));
      expect(toCome(l, 2026, 10), 800);
      final october = monthPlan(LedgerRecurring(l), 2026, 10);
      expect(october[15]!.single.dueOn(now), isTrue);
      expect(l.recurringCommands.bookDue().booked, 1);
      expect(
        [
          for (final e in l.entries.all)
            if (e.recurring == 'gym') e.date,
        ],
        [day(2026, 10, 15)],
      );
    });

    test('kept from before, given its first month by book step 8: asked '
        'for from its start, whatever today', () {
      now = day(2026, 12, 2);
      final l = book(recurring: [gym.copyWith(firstDue: gym.startMonth)]);
      final item = l.recurring.all.single;
      expect(l.recurringService.firstOpenMonth(item), day(2026, 10, 1));
      expect(l.recurringService.pendingDate(item), day(2026, 10, 15));
    });

    test('a start set back before the day it is saved asks for nothing '
        'before that month (R87-1)', () {
      now = day(2026, 10, 31);
      final l = book();
      l.recurringCommands.saveRecurring(gym.withStart(day(2026, 1, 15)));
      final item = l.recurring.all.single;
      expect(l.recurringService.firstOpenMonth(item), day(2026, 10, 1));
      expect(l.recurringService.pendingDate(item), day(2026, 10, 15));
      expect(toCome(l, 2026, 9), 0);
    });

    test('a start ahead is asked for from its first day', () {
      now = day(2026, 10, 20);
      final l = book();
      l.recurringCommands.saveRecurring(gym.withStart(day(2026, 12, 3)));
      expect(l.recurring.all.single.firstDue, day(2026, 12, 1));
    });
  });

  group('R90-3: a first booking written ahead', () {
    final rent = Recurring(
      id: 'rent',
      name: '房租',
      amount: 12000,
      day: 5,
      account: 'bank',
      category: '居家',
      start: DateTime.utc(2026, 12, 1),
    );
    Entry ahead() => Entry(
      id: 'feb',
      date: day(2027, 2, 5),
      type: EntryType.expense,
      amount: 12000,
      account: 'bank',
      category: '居家',
      recurring: 'rent',
    );

    for (final saved in [false, true]) {
      test('leaves December and January asked for '
          '(${saved ? 'saved now' : 'kept from before'})', () {
        now = day(2026, 12, 2);
        final l = book(recurring: saved ? const [] : [rent]);
        if (saved) l.recurringCommands.saveRecurring(rent);
        expect(
          l.recurringService.pendingDate(l.recurring.all.single),
          day(2026, 12, 5),
        );
        l.entryCommands.add(ahead());
        final item = l.recurring.all.single;
        expect(item.firstDue, day(2026, 12, 1));
        expect(l.recurringService.pendingDate(item), day(2026, 12, 5));
        expect(
          l.recurringService.unpostedDates(
            item,
            from: day(2026, 12, 1),
            to: day(2027, 1, 31),
          ),
          [day(2026, 12, 5), day(2027, 1, 5)],
        );
        expect(toCome(l, 2026, 12), 12000);
        expect(toCome(l, 2027, 1), 12000);
      });
    }

    test('an item given its first month by book step 8 keeps it when a '
        'first booking is written ahead', () {
      now = day(2026, 12, 2);
      final kept = rent.withStart(day(2026, 11, 1));
      final l = book(recurring: [kept.copyWith(firstDue: kept.startMonth)]);
      l.entryCommands.add(ahead());
      final item = l.recurring.all.single;
      expect(item.firstDue, day(2026, 11, 1));
      expect(l.recurringService.pendingDate(item), day(2026, 11, 1));
    });
  });
}

extension on Recurring {
  /// This item from [start], on its day of the month.
  Recurring withStart(DateTime start) => Recurring(
    id: id,
    name: name,
    amount: amount,
    day: start.day,
    account: account,
    category: category,
    auto: auto,
    start: start,
  );
}
