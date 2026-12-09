import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/calc/recurring_schedule.dart';
import 'package:ledger_recurring/calc/recurring_totals.dart';
import 'package:ledger_recurring/calc/subscriptions.dart';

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
