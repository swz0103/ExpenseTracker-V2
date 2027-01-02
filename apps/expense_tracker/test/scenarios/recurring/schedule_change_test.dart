import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/recurring/model/recurring_form.dart';
import 'package:flutter_test/flutter_test.dart';

/// Changing when a recurring item falls due, through its form, moves the
/// days still to come: each of them is booked or asked for, none is taken
/// by what was booked before, and no period is asked for twice.
void main() {
  DateTime day(int y, int m, int d) => DateTime.utc(y, m, d);

  late DateTime now;

  Ledger book({
    List<Recurring> recurring = const [],
    List<Entry> entries = const [],
  }) => Ledger(
    today: now,
    clock: () => now,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 1000000)],
    categories: [Category('居家', 'home', 0xFF5B8DB0)],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: recurring,
  );

  /// A new item of 1,000, made through its form on [made].
  Ledger made(
    DateTime made, {
    RepeatUnit unit = RepeatUnit.month,
    bool auto = true,
  }) {
    now = made;
    final ledger = book();
    final form = RecurringForm(ledger)
      ..name = '房租'
      ..account = 'bank'
      ..category = '居家'
      ..amount = 1000
      ..unit = unit
      ..auto = auto;
    expect(form.save(), isTrue);
    ledger.recurringCommands.bookDue();
    return ledger;
  }

  Recurring item(Ledger ledger) => ledger.recurring.all.single;

  /// Opens the app every day up to [to]: the days asked about instead of
  /// being booked by themselves. An item booked by hand is confirmed on
  /// the day it falls due unless [confirm] is off.
  Set<DateTime> live(Ledger ledger, DateTime to, {bool confirm = true}) {
    final asked = <DateTime>{};
    while (now.isBefore(to)) {
      now = now.add(const Duration(days: 1));
      ledger.checkDay();
      for (final held in ledger.recurringCommands.bookDue().held) {
        asked.addAll(held.days);
      }
      if (confirm && !item(ledger).auto) {
        for (final due in ledger.recurringService.due) {
          ledger.recurringCommands.confirm(due);
        }
      }
    }
    return asked;
  }

  void change(Ledger ledger, void Function(RecurringForm form) edit) {
    final form = RecurringForm(ledger, old: item(ledger));
    edit(form);
    expect(form.save(), isTrue);
  }

  List<DateTime> bookedFrom(Ledger ledger, DateTime from) => [
    for (final e in ledger.entries.all)
      if (!e.date.isBefore(from)) e.date,
  ]..sort();

  List<DateTime> waiting(Ledger ledger) => ledger.recurringService
      .unpostedDates(item(ledger), from: DateTime.utc(1), to: now);

  group('every day to come is booked', () {
    for (final auto in [true, false]) {
      test('from the 10th to the 5th, ${auto ? 'by itself' : 'by hand'}', () {
        final ledger = made(day(2026, 5, 10), auto: auto);
        live(ledger, day(2026, 12, 20));
        change(ledger, (form) => form.setDayOfMonth(5));
        expect(ledger.recurringService.nextDate(item(ledger)), day(2027, 1, 5));
        expect(live(ledger, day(2027, 3, 31)), isEmpty);
        expect(bookedFrom(ledger, day(2026, 12, 1)), [
          day(2026, 12, 10),
          day(2027, 1, 5),
          day(2027, 2, 5),
          day(2027, 3, 5),
        ]);
      });
    }

    test('from the 31st to the 1st, the day after the last was paid', () {
      final ledger = made(day(2026, 10, 31));
      live(ledger, day(2026, 12, 31));
      change(ledger, (form) => form.setDayOfMonth(1));
      live(ledger, day(2027, 2, 28));
      expect(bookedFrom(ledger, day(2026, 12, 1)), [
        day(2026, 12, 31),
        day(2027, 1, 1),
        day(2027, 2, 1),
      ]);
    });

    test('a start moved ahead', () {
      final ledger = made(day(2026, 5, 10));
      live(ledger, day(2026, 12, 20));
      change(ledger, (form) => form.start = day(2027, 2, 10));
      live(ledger, day(2027, 4, 30));
      expect(bookedFrom(ledger, day(2026, 12, 11)), [
        day(2027, 2, 10),
        day(2027, 3, 10),
        day(2027, 4, 10),
      ]);
    });

    test('from every week to every month', () {
      final ledger = made(day(2026, 9, 7), unit: RepeatUnit.week);
      live(ledger, day(2026, 12, 20));
      change(ledger, (form) => form.unit = RepeatUnit.month);
      live(ledger, day(2027, 3, 31));
      expect(bookedFrom(ledger, day(2026, 12, 20)), [
        day(2027, 1, 7),
        day(2027, 2, 7),
        day(2027, 3, 7),
      ]);
    });

    test('from Mondays to Sundays', () {
      // 2026-12-21 is a Monday.
      final ledger = made(day(2026, 9, 7), unit: RepeatUnit.week);
      live(ledger, day(2026, 12, 22));
      change(ledger, (form) => form.setWeekday(DateTime.sunday));
      live(ledger, day(2027, 1, 12));
      expect(bookedFrom(ledger, day(2026, 12, 20)), [
        day(2026, 12, 21),
        day(2026, 12, 27),
        day(2027, 1, 3),
        day(2027, 1, 10),
      ]);
    });

    test('from every month to every second month', () {
      final ledger = made(day(2026, 5, 10));
      live(ledger, day(2026, 12, 20));
      change(ledger, (form) => form.step(1));
      live(ledger, day(2027, 6, 30));
      // May 2026, then every second month: 2027's January, March and May.
      expect(bookedFrom(ledger, day(2026, 12, 11)), [
        day(2027, 1, 10),
        day(2027, 3, 10),
        day(2027, 5, 10),
      ]);
    });

    test('from every month to every year', () {
      final ledger = made(day(2026, 5, 10));
      live(ledger, day(2026, 12, 20));
      change(ledger, (form) => form.unit = RepeatUnit.year);
      live(ledger, day(2028, 12, 31));
      expect(bookedFrom(ledger, day(2026, 12, 11)), [
        day(2027, 5, 10),
        day(2028, 5, 10),
      ]);
    });

    test('a quarterly item moved to an earlier day keeps its months', () {
      final ledger = made(day(2026, 1, 10));
      change(ledger, (form) => form.step(2));
      live(ledger, day(2026, 11, 20));
      change(ledger, (form) => form.setDayOfMonth(5));
      live(ledger, day(2027, 4, 30));
      expect(bookedFrom(ledger, day(2026, 10, 1)), [
        day(2026, 10, 10),
        day(2027, 1, 5),
        day(2027, 4, 5),
      ]);
    });
  });

  group('the period of the change is asked for once', () {
    test('already booked: a later day of the same month waits for the '
        'next', () {
      final ledger = made(day(2026, 10, 10));
      live(ledger, day(2026, 12, 20));
      change(ledger, (form) => form.setDayOfMonth(25));
      live(ledger, day(2027, 2, 28));
      expect(bookedFrom(ledger, day(2026, 12, 1)), [
        day(2026, 12, 10),
        day(2027, 1, 25),
        day(2027, 2, 25),
      ]);
    });

    test('already booked: a later day of the same week, too', () {
      // 2026-12-14 is a Monday, 2026-12-25 a Friday.
      final ledger = made(day(2026, 11, 2), unit: RepeatUnit.week);
      live(ledger, day(2026, 12, 15));
      change(ledger, (form) => form.setWeekday(DateTime.friday));
      live(ledger, day(2027, 1, 2));
      expect(bookedFrom(ledger, day(2026, 12, 8)), [
        day(2026, 12, 14),
        day(2026, 12, 25),
        day(2027, 1, 1),
      ]);
    });

    test('not yet due: moved to a later day, booked on it', () {
      final ledger = made(day(2026, 10, 10));
      live(ledger, day(2026, 12, 7));
      change(ledger, (form) => form.setDayOfMonth(25));
      live(ledger, day(2027, 1, 31));
      expect(bookedFrom(ledger, day(2026, 12, 1)), [
        day(2026, 12, 25),
        day(2027, 1, 25),
      ]);
    });

    test('not yet due: moved to a day gone by, asked about rather than '
        'booked by itself', () {
      final ledger = made(day(2026, 10, 10));
      live(ledger, day(2026, 12, 7));
      change(ledger, (form) => form.setDayOfMonth(5));
      expect(waiting(ledger), [day(2026, 12, 5)]);
      final due = ledger.recurringCommands.bookDue();
      expect(due.booked, 0);
      expect(due.held.single.days, [day(2026, 12, 5)]);
      // Booked as the person answers, on that day; January by itself.
      ledger.recurringCommands.bookDays(
        due.held.single.item,
        due.held.single.days,
      );
      expect(live(ledger, day(2027, 1, 31)), isEmpty);
      expect(bookedFrom(ledger, day(2026, 12, 1)), [
        day(2026, 12, 5),
        day(2027, 1, 5),
      ]);
    });

    test('months left unpaid before the change are still asked for, on '
        'the days they had', () {
      final ledger = made(day(2026, 9, 10), auto: false);
      live(ledger, day(2026, 10, 15));
      live(ledger, day(2026, 12, 20), confirm: false);
      expect(waiting(ledger), [day(2026, 11, 10), day(2026, 12, 10)]);
      change(ledger, (form) => form.setDayOfMonth(5));
      expect(waiting(ledger), [day(2026, 11, 10), day(2026, 12, 5)]);
    });

    test('from every month to every week: no week before is made up', () {
      // 2026-12-19 is a Saturday, as the start, 2026-10-10, is.
      final ledger = made(day(2026, 10, 10));
      live(ledger, day(2026, 12, 20));
      change(ledger, (form) => form.unit = RepeatUnit.week);
      expect(waiting(ledger), isEmpty);
      live(ledger, day(2027, 1, 3));
      expect(bookedFrom(ledger, day(2026, 12, 1)), [
        day(2026, 12, 10),
        day(2026, 12, 26),
        day(2027, 1, 2),
      ]);
    });

    test('changed twice and back again: as it was', () {
      final ledger = made(day(2026, 10, 10));
      live(ledger, day(2026, 12, 20));
      change(ledger, (form) => form.setDayOfMonth(25));
      change(ledger, (form) => form.setDayOfMonth(5));
      change(ledger, (form) => form.setDayOfMonth(10));
      live(ledger, day(2027, 2, 28));
      expect(bookedFrom(ledger, day(2026, 12, 1)), [
        day(2026, 12, 10),
        day(2027, 1, 10),
        day(2027, 2, 10),
      ]);
    });
  });

  test('a booking of before the change deleted lets its own day go, and '
      'put back books it again', () {
    final ledger = made(day(2026, 10, 10));
    live(ledger, day(2026, 12, 20));
    change(ledger, (form) => form.setDayOfMonth(5));
    final december = ledger.entries.all.singleWhere(
      (e) => e.date == day(2026, 12, 10),
    );
    ledger.entryCommands.remove(december.id);
    expect(item(ledger).skipped, {day(2026, 12, 10)});
    expect(waiting(ledger), isEmpty);
    ledger.entryCommands.restore(december);
    expect(item(ledger).skipped, isEmpty);
    expect(waiting(ledger), isEmpty);
    expect(ledger.recurringService.dueDayOf(december), day(2026, 12, 10));
  });

  group('an item changed by a version that kept no earlier days', () {
    Entry paid(int month) => Entry(
      id: 'paid$month',
      date: day(2026, month, 10),
      type: EntryType.expense,
      amount: 1000,
      account: 'bank',
      category: '居家',
      recurring: 'rent',
    );

    // Due on the 10th until December, then on the 5th: January's was
    // neither booked nor asked for.
    Ledger before({bool auto = true}) => book(
      recurring: [
        Recurring(
          id: 'rent',
          name: '房租',
          amount: 1000,
          day: 5,
          account: 'bank',
          category: '居家',
          auto: auto,
          start: day(2026, 6, 5),
          firstDue: day(2026, 5, 1),
        ),
      ],
      entries: [for (var m = 5; m <= 12; m++) paid(m)],
    );

    test('the day it lost is asked about, not booked by itself, then the '
        'next are booked as usual', () {
      now = day(2027, 1, 20);
      final ledger = before();
      final due = ledger.recurringCommands.bookDue();
      expect(due.booked, 0);
      expect(due.held.single.days, [day(2027, 1, 5)]);
      expect(ledger.entries.all, hasLength(8));
      // Not answered: asked again the next day.
      now = day(2027, 1, 21);
      ledger.checkDay();
      final again = ledger.recurringCommands.bookDue();
      expect(again.booked, 0);
      expect(again.held.single.days, [day(2027, 1, 5)]);
      // Let go, as one already written by hand would be.
      ledger.recurringCommands.skipAll(
        again.held.single.item,
        again.held.single.days,
      );
      expect(live(ledger, day(2027, 3, 31)), isEmpty);
      expect(bookedFrom(ledger, day(2027, 1, 1)), [
        day(2027, 2, 5),
        day(2027, 3, 5),
      ]);
    });

    test('one booked by hand shows the day as due', () {
      now = day(2027, 1, 20);
      final ledger = before(auto: false);
      ledger.recurringCommands.bookDue();
      expect(
        ledger.recurringService.pendingDate(item(ledger)),
        day(2027, 1, 5),
      );
    });
  });
}
