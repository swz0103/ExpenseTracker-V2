import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/calc/recurring_schedule.dart';
import 'package:ledger_recurring/src/calc/recurring_totals.dart';
import 'package:ledger_recurring/src/calc/subscriptions.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../support/fake_reads.dart';
import '../support/month.dart';

void main() {
  group('RecurringTotals', () {
    test('what is still to come counts spending not settled', () {
      final totals = RecurringTotals(reads(), today: today);
      final plan = monthPlan(reads(), 2026, 10);
      // Netflix 480; the yen item counts nothing, the salary is income.
      expect(totals.toCome(plan), 480);
      // R87-4: a day's spending and its income apart, never added.
      expect(totals.onDay(plan[25]!, income: false), 480);
      expect(totals.onDay(plan[25]!, income: true), 50000);
      // A day not asked for adds nothing (R90-4).
      final notAsked = [
        for (final x in plan[25]!) Due(x.item, x.day, null, asked: false),
      ];
      expect(totals.onDay(notAsked, income: false), 0);
      // Nor a day let go (R95-5).
      final letGo = [
        for (final x in plan[25]!) Due(x.item, x.day, null, skipped: true),
      ];
      expect(totals.onDay(letGo, income: false), 0);
    });

    test('本月合計 leaves out the days let go', () {
      final totals = RecurringTotals(reads(), today: today);
      expect(totals.thisMonth(income: false), 12000 + 480);
      expect(totals.thisMonth(income: true), 50000);
    });

    test('本月合計 leaves out a day the book does not ask for: the month '
        'is the sum of its days (review 158, R158-6)', () {
      // Rent on the 1st, first open in November: October asks nothing.
      final october = DateTime.utc(2026, 10, 20);
      final rent = Recurring(
        id: 'rent',
        name: '房租',
        amount: 12000,
        day: 1,
        account: 'bank',
        category: 'home',
        start: DateTime.utc(2026, 1, 1),
      );
      final book = FakeReads([rent], opens: {'rent': DateTime.utc(2026, 11)});
      final totals = RecurringTotals(book, today: october);
      final plan = monthPlan(book, 2026, 10);
      expect(totals.thisMonth(income: false), 0);
      expect(totals.toCome(plan), 0);
      // November asks for it.
      final november = RecurringTotals(book, today: DateTime.utc(2026, 11, 2));
      expect(november.thisMonth(income: false), 12000);
    });

    test('本月合計 is the sum of its days, each way', () {
      final book = reads();
      final totals = RecurringTotals(book, today: today);
      final plan = monthPlan(book, today.year, today.month);
      for (final income in [false, true]) {
        expect(
          totals.thisMonth(income: income),
          plan.values.fold(
            0,
            (sum, d) => sum + totals.onDay(d, income: income),
          ),
          reason: income ? '收入' : '支出',
        );
      }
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
}
