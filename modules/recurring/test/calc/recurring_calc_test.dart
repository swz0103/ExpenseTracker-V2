import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/calc/period_status.dart';
import 'package:ledger_recurring/calc/recurring_schedule.dart';
import 'package:ledger_recurring/calc/recurring_totals.dart';
import 'package:ledger_recurring/calc/subscriptions.dart';
import 'package:ledger_recurring/model/recurring.dart';

import '../support/fake_reads.dart';

void main() {
  final today = DateTime.utc(2026, 10, 20);
  final rent = Recurring(
    id: 'rent',
    name: '房租',
    amount: 12000,
    day: 1,
    account: 'bank',
    category: 'home',
    start: DateTime.utc(2026, 1, 1),
  );
  final netflix = Recurring(
    id: 'nf',
    name: 'Netflix',
    amount: 15,
    day: 25,
    account: 'usd',
    category: 'fun',
    start: DateTime.utc(2026, 1, 25),
  );
  final pay = Recurring(
    id: 'pay',
    name: '薪水',
    amount: 50000,
    day: 25,
    income: true,
    account: 'bank',
    category: 'pay',
    start: DateTime.utc(2026, 1, 25),
  );
  final yen = Recurring(
    id: 'yen',
    name: '日本會員',
    amount: 1000,
    day: 9,
    account: 'jpy',
    category: 'fun',
    start: DateTime.utc(2026, 1, 9),
  );
  final insurance = Recurring(
    id: 'ins',
    name: '保險',
    amount: 6000,
    day: 1,
    unit: RepeatUnit.year,
    account: 'bank',
    category: 'ins',
    start: DateTime.utc(2025, 3, 1),
  );
  final paused = Recurring(
    id: 'gym',
    name: '健身房',
    amount: 999,
    day: 3,
    account: 'bank',
    category: 'fun',
    active: false,
    start: DateTime.utc(2026, 1, 3),
  );
  final skipping = Recurring(
    id: 'skip',
    name: '雜誌',
    amount: 100,
    day: 3,
    account: 'bank',
    category: 'fun',
    start: DateTime.utc(2026, 1, 3),
    skipped: {DateTime.utc(2026, 10, 3)},
  );

  FakeReads reads() => FakeReads(
    [rent, netflix, pay, yen, insurance, paused, skipping],
    booked: {
      'rent': {DateTime.utc(2026, 10, 1): bookingOf(rent, today)},
    },
    // US$15.00 at 32.
    worths: {'nf': 480},
    unrated: {'yen'},
  );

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

  group('RecurringTotals', () {
    test('what is still to come counts spending not settled', () {
      final totals = RecurringTotals(reads(), today: today);
      final plan = monthPlan(reads(), 2026, 10);
      // Netflix 480; the yen item counts nothing, the salary is income.
      expect(totals.toCome(plan), 480);
      expect(totals.onDay(plan[25]!), 50480);
    });

    test('本月合計 leaves out the days let go', () {
      final totals = RecurringTotals(reads(), today: today);
      expect(totals.thisMonth(income: false), 12000 + 480);
      expect(totals.thisMonth(income: true), 50000);
    });

    test('a year of each spending item, the dearest first; one worth '
        'nothing left out and named', () {
      final totals = RecurringTotals(reads(), today: today);
      // Rent 144,000; Netflix 5,760; 雜誌 11 months; 保險 once.
      expect(totals.yearlyRows, [
        (rent, 144000),
        (insurance, 6000),
        (netflix, 5760),
        (skipping, 1100),
      ]);
      expect(totals.yearly, 144000 + 6000 + 5760 + 1100);
      expect(totals.unrated, [yen]);
      expect(yearlyCosts(reads(), today: today), totals.yearlyRows);
    });
  });

  test('每月 is one rule, rounded half away from zero (review 81 #2)', () {
    expect(perMonth(1200), 100);
    expect(perMonth(1206), 101);
    expect(perMonth(1205), 100);
  });
}
