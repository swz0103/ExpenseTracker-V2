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

  group('firstShown', () {
    test('this month: the first day from today with something to book, '
        'else the first not booked', () {
      final plan = monthPlan(reads(), 2026, 10);
      expect(firstShown(plan, today, 2026, 10), 25);
      final late = DateTime.utc(2026, 10, 28);
      expect(firstShown(plan, late, 2026, 10), 9);
    });

    test('another month, or one all settled: its first day with anything; '
        'none for an empty month', () {
      final plan = monthPlan(reads(), 2026, 11);
      expect(firstShown(plan, today, 2026, 11), 1);
      final settled = {
        1: [Due(rent, DateTime.utc(2026, 10, 1), null, skipped: true)],
      };
      expect(firstShown(settled, today, 2026, 10), 1);
      expect(firstShown(const {}, today, 2026, 10), isNull);
    });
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
      'never 到期, not still to come, not the day shown first', () {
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
    final october = monthPlan(book, 2026, 10);
    final late = DateTime.utc(2026, 10, 28);
    expect(firstShown(october, late, 2026, 10), 25);
    expect(monthPlan(book, 2026, 11)[1]!.single.asked, isTrue);
  });
}
