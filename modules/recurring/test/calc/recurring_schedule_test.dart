import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/calc/period_status.dart';
import 'package:ledger_recurring/src/calc/recurring_schedule.dart';

import 'package:ledger_recurring/src/calc/recurring_totals.dart';

import '../support/fake_reads.dart';
import '../support/month.dart';

void main() {
  group('monthPlan', () {
    test('each day with what falls due, the dearest first, booked and let '
        'go marked; a paused item left out', () {
      final plan = monthPlan(reads(), 2026, 10);
      expect(plan.keys.toList()..sort(), [1, 3, 9, 25]);
      expect(plan[1]!.single.booked, isNotNull);
      expect(plan[1]!.single.settled, isTrue);
      final third = plan[3]!.single;
      expect(third.item, skipping);
      expect(third.skipped, isTrue);
      expect(third.booked, isNull);
      expect(third.settled, isTrue);
      expect([for (final d in plan[25]!) d.item.id], ['pay', 'nf']);
      expect(plan[25]!.first.settled, isFalse);
    });

    test('a day written by hand is booked, not booked once more', () {
      final day = DateTime.utc(2026, 10, 9);
      final before = monthPlan(reads(), 2026, 10)[9]!.single;
      expect(before.open, isTrue);
      final written = bookingOf(before.item, day);
      final after = monthPlan(
        reads()..hand[before.item.id] = {day: written},
        2026,
        10,
      )[9]!.single;
      expect(after.booked, same(written));
      expect(after.open, isFalse);
    });

    test('where a day stands', () {
      final plan = monthPlan(reads(), 2026, 10);
      expect(plan[1]!.single.statusOn(today), RecurringPeriodStatus.booked);
      expect(plan[3]!.single.statusOn(today), RecurringPeriodStatus.skipped);
      expect(plan[9]!.single.statusOn(today), RecurringPeriodStatus.due);
      expect(plan[25]!.first.statusOn(today), RecurringPeriodStatus.upcoming);
      expect(
        Due(paused, DateTime.utc(2026, 10, 3), null).statusOn(today),
        RecurringPeriodStatus.paused,
      );
    });
  });

  group('MonthAgenda', () {
    test('what is still to book, a day at a time, and what is done with', () {
      final agenda = MonthAgenda(monthPlan(reads(), 2026, 10));
      expect([for (final x in agenda.open) x.item.id], ['yen', 'pay', 'nf']);
      expect(agenda.openDays.map((d, l) => MapEntry(d.day, l.length)), {
        9: 1,
        25: 2,
      });
      expect(agenda.booked.single.item, rent);
      expect(agenda.skipped.single.item, skipping);
      expect(agenda.notAsked, isEmpty);
      expect(agenda.nothingSettled, isFalse);
      expect(MonthAgenda(const {}).nothingSettled, isTrue);
      expect(MonthAgenda(const {}).open, isEmpty);
    });

    test('a day not asked for is neither to book nor done; one booked by '
        'hand before then is booked', () {
      final first = DateTime.utc(2026, 10, 1);
      final agenda = MonthAgenda({
        1: [
          Due(rent, first, null, asked: false),
          Due(netflix, first, bookingOf(netflix, first), asked: false),
        ],
      });
      expect(agenda.open, isEmpty);
      expect(agenda.notAsked.single.item, rent);
      expect(agenda.booked.single.item, netflix);
    });

    List<String> offered(
      int year,
      int month, {
      DateTime? on,
      Map<String, DateTime> next = const {},
      FakeReads? book,
    }) {
      final agenda = MonthAgenda(monthPlan(book ?? reads(), year, month));
      return [
        for (final x in agenda.open)
          if (agenda.offers(
            x,
            on ?? today,
            next: (item) => next[item.id] ?? x.day,
          ))
            x.item.id,
      ];
    }

    test('入帳 is offered on every day come; none waiting, on the nearest '
        'of this month alone', () {
      // The yen item's 9th has come: the 25th waits its turn.
      expect(offered(2026, 10), ['yen']);
      // On the 28th all have come.
      final late = DateTime.utc(2026, 10, 28);
      expect(offered(2026, 10, on: late), ['yen', 'pay', 'nf']);
      final ahead = FakeReads([pay, netflix]);
      expect(offered(2026, 10, book: ahead), ['pay']);
    });

    test('not on a day of a later month, which a booking of today would not '
        'settle; nor on an item with an earlier day to book', () {
      expect(offered(2026, 11), isEmpty);
      // Every day of a month gone by has come.
      expect(offered(2026, 9), ['rent', 'skip', 'yen', 'pay', 'nf']);
      final ahead = FakeReads([pay, netflix]);
      expect(
        offered(
          2026,
          10,
          book: ahead,
          next: {'pay': DateTime.utc(2026, 9, 25)},
        ),
        isEmpty,
      );
    });
  });

  test('the first earlier month with a day to book, when one waits', () {
    final start = DateTime.utc(2026, 8, 1);
    FakeBook book({Set<DateTime> skipped = const {}}) => FakeBook(
      [rent.copyWith(skipped: skipped), netflix],
      opens: {'rent': start, 'nf': DateTime.utc(2026, 9, 1)},
    );
    expect(earlierMonthWaiting(book(), today), (2026, 8));
    expect(
      earlierMonthWaiting(book(skipped: {DateTime.utc(2026, 8, 1)}), today),
      (2026, 9),
    );
    // This month's own days are on the page already.
    final now = FakeBook([rent], opens: {'rent': DateTime.utc(2026, 10, 1)});
    expect(now.due, [rent]);
    expect(earlierMonthWaiting(now, today), isNull);
    expect(earlierMonthWaiting(FakeBook([]), today), isNull);
  });

  test('nextTimes: the next days however far apart', () {
    expect(nextTimes(insurance, today, count: 2), [
      DateTime.utc(2027, 3, 1),
      DateTime.utc(2028, 3, 1),
    ]);
    expect(nextTimes(rent, today), [
      DateTime.utc(2026, 11, 1),
      DateTime.utc(2026, 12, 1),
      DateTime.utc(2027, 1, 1),
    ]);
  });

  test('R87-1: a day before the item\'s first open month is not asked for: '
      'never 到期, not still to come, not among the days to book', () {
    // Rent's first month asked for is November; Netflix is asked always.
    final book = FakeReads(
      [rent, netflix],
      worths: {'nf': 480},
      opens: {'rent': DateTime.utc(2026, 11, 1)},
    );
    final september = monthPlan(book, 2026, 9);
    final first = september[1]!.single;
    expect(first.asked, isFalse);
    expect(first.open, isFalse);
    expect(first.settled, isFalse);
    expect(first.dueOn(today), isFalse);
    expect(september[25]!.single.dueOn(today), isTrue);
    expect(RecurringTotals(book, today: today).toCome(september), 480);
    // October: rent on the 1st is not asked for, so Netflix's 25th is
    // the day with something to book.
    final october = MonthAgenda(monthPlan(book, 2026, 10));
    expect(october.openDays.keys, [DateTime.utc(2026, 10, 25)]);
    expect(october.notAsked.single.item, rent);
    expect(monthPlan(book, 2026, 11)[1]!.single.asked, isTrue);
  });
}
