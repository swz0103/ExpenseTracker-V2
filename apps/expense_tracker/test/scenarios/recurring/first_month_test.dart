import 'package:expense_tracker/src/app/ledger_recurring.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/ledger_recurring.dart';
import 'package:ledger_recurring/testing.dart';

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
        '還沒扣 of October is 800, and the automatic booking books it', () {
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

  group('R95-1: an item never booked, its day or start changed', () {
    final rent = Recurring(
      id: 'rent',
      name: '房租',
      amount: 12000,
      day: 1,
      account: 'bank',
      category: '居家',
      start: DateTime.utc(2026, 12, 2),
    );
    int thisMonth(Ledger l) =>
        RecurringTotals(LedgerRecurring(l), today: l.today).ofMonth(
          monthPlan(LedgerRecurring(l), l.today.year, l.today.month),
          income: false,
        );
    bool reminded(Ledger l, DateTime on) =>
        reminderBookOf(l)
            .reminders()
            .any((r) => r.recurring == 'rent' && r.day == on);

    test('day 1 to 15 on 12/2: 12/15 is asked for and reminded, and 本月合計 '
        'agrees with 還沒扣', () {
      now = day(2026, 12, 2);
      final l = book();
      l.recurringCommands.saveRecurring(rent);
      expect(l.recurring.all.single.firstDue, day(2027, 1, 1));
      l.recurringCommands.saveRecurring(
        Recurring(
          id: 'rent',
          name: '房租',
          amount: 12000,
          day: 15,
          account: 'bank',
          category: '居家',
          start: DateTime.utc(2026, 12, 2),
          firstDue: l.recurring.all.single.firstDue,
        ),
      );
      final item = l.recurring.all.single;
      expect(item.firstDue, day(2026, 12, 1));
      expect(l.recurringService.pendingDate(item), day(2026, 12, 15));
      expect(reminded(l, day(2026, 12, 15)), isTrue);
      expect(toCome(l, 2026, 12), 12000);
      expect(thisMonth(l), toCome(l, 2026, 12));
    });

    test(
      'the start moved back from 2027-02-10 to 12/2: 12/10 is asked for',
      () {
        now = day(2026, 12, 2);
        final l = book();
        Recurring from(DateTime start) => Recurring(
          id: 'rent',
          name: '房租',
          amount: 12000,
          day: 10,
          account: 'bank',
          category: '居家',
          start: start,
          firstDue: l.recurring.byId('rent')?.firstDue,
        );
        l.recurringCommands.saveRecurring(from(day(2027, 2, 10)));
        expect(l.recurring.all.single.firstDue, day(2027, 2, 1));
        l.recurringCommands.saveRecurring(from(day(2026, 12, 2)));
        final item = l.recurring.all.single;
        expect(item.firstDue, day(2026, 12, 1));
        expect(l.recurringService.pendingDate(item), day(2026, 12, 10));
        expect(reminded(l, day(2026, 12, 10)), isTrue);
        expect(thisMonth(l), toCome(l, 2026, 12));
      },
    );

    test('nothing before the month it had, nor before this month, is asked '
        'for; an item booked keeps its month', () {
      now = day(2026, 12, 2);
      final l = book();
      l.recurringCommands.saveRecurring(rent);
      // Back to a start in the spring: still only from December.
      l.recurringCommands.saveRecurring(
        rent.withStart(day(2026, 4, 1)).copyWith(firstDue: day(2027, 1, 1)),
      );
      expect(l.recurring.all.single.firstDue, day(2026, 12, 1));
      l.entryCommands.add(
        l.recurringService
            .booking(l.recurring.all.single, day: day(2026, 12, 1))
            .withId('b'),
      );
      final booked = l.recurring.all.single;
      l.recurringCommands.saveRecurring(
        booked.withStart(day(2026, 6, 1)).copyWith(firstDue: booked.firstDue),
      );
      expect(l.recurring.all.single.firstDue, booked.firstDue);
    });
  });

  group('R95-2: an item still without a first month', () {
    const old = Recurring(
      id: 'old',
      name: '管理費',
      amount: 1500,
      day: 20,
      account: 'bank',
      category: '居家',
    );

    test('one kept before items had a start is pinned at its first save, '
        'to this month, and given a start keeps asking from it', () {
      now = day(2026, 12, 2);
      final l = book(recurring: [old]);
      l.recurringCommands.saveRecurring(old.copyWith(name: '大樓管理費'));
      expect(l.recurring.all.single.firstDue, day(2026, 12, 1));
      l.recurringCommands.saveRecurring(
        l.recurring.all.single.withStart(day(2026, 12, 2)),
      );
      expect(l.recurring.all.single.firstDue, day(2026, 12, 1));
      now = day(2027, 1, 3);
      l.checkDay();
      expect(
        l.recurringService.pendingDate(l.recurring.all.single),
        day(2026, 12, 2),
      );
    });

    test('one an older app added to a book step 8 had brought up is '
        'pinned when the ledger first reads it, and no longer rolls', () {
      now = day(2026, 12, 2);
      final added = old.withStart(day(2026, 11, 25));
      final l = book(recurring: [added]);
      expect(l.recurringCommands.bookDue().booked, 0);
      // From the later of its start and the 1st: its first day is 12/25.
      expect(l.recurring.all.single.firstDue, day(2026, 12, 1));
      now = day(2027, 1, 2);
      l.checkDay();
      expect(
        l.recurringService.pendingDate(l.recurring.all.single),
        day(2026, 12, 25),
      );
    });
  });

  group('R95-6: resuming an item never booked', () {
    test('asks for it from this month; the days before stay 不用記, not '
        'written into skipped', () {
      now = day(2026, 12, 2);
      final tea = Recurring(
        id: 'tea',
        name: '早餐',
        amount: 50,
        day: 1,
        unit: RepeatUnit.day,
        account: 'bank',
        category: '居家',
        active: false,
        start: DateTime.utc(2025, 6, 1),
        firstDue: DateTime.utc(2025, 6, 1),
      );
      final l = book(recurring: [tea]);
      l.recurringCommands.resume(tea);
      final item = l.recurring.all.single;
      expect(item.active, isTrue);
      expect(item.firstDue, day(2026, 12, 1));
      expect(item.skipped, {day(2026, 12, 1)});
      expect(l.recurringService.pendingDate(item), day(2026, 12, 2));
      final november = monthPlan(LedgerRecurring(l), 2026, 11);
      expect(november.values.expand((d) => d).every((x) => !x.asked), isTrue);
    });

    test('an item booked lets its missed days go as before', () {
      now = day(2026, 12, 2);
      final rent = Recurring(
        id: 'rent',
        name: '房租',
        amount: 12000,
        day: 5,
        account: 'bank',
        category: '居家',
        active: false,
        start: DateTime.utc(2026, 8, 5),
        firstDue: DateTime.utc(2026, 8, 1),
      );
      final l = book(recurring: [rent]);
      l.entryCommands.add(
        l.recurringService.booking(rent, day: day(2026, 8, 5)).withId('aug'),
      );
      l.recurringCommands.resume(l.recurring.all.single);
      final item = l.recurring.all.single;
      expect(item.firstDue, day(2026, 8, 1));
      expect(item.skipped, {
        day(2026, 9, 5),
        day(2026, 10, 5),
        day(2026, 11, 5),
      });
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
