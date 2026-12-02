import 'package:expense_tracker/src/app/ledger_recurring.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:ledger_recurring/calc/recurring_schedule.dart';
import 'package:ledger_recurring/calc/recurring_totals.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review 54 7: the recurring screens' sums, in NT$ at today's rate.
void main() {
  const rent = Recurring(
    id: 'rent',
    name: '房租',
    amount: 12000,
    day: 1,
    account: 'bank',
    category: '居家',
  );
  const netflix = Recurring(
    id: 'nf',
    name: 'Netflix',
    amount: 1500,
    day: 5,
    account: 'usd',
    category: '娛樂',
  );
  const pay = Recurring(
    id: 'pay',
    name: '薪水',
    amount: 50000,
    day: 5,
    income: true,
    account: 'bank',
    category: '薪水',
  );
  const yen = Recurring(
    id: 'yen',
    name: '日本會員',
    amount: 1000,
    day: 9,
    account: 'jpy',
    category: '娛樂',
  );

  Ledger book() => Ledger(
    today: DateTime.utc(2026, 10, 20),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      Account('jpy', '日圓', AccountKind.bank, 0, currency: 'JPY'),
    ],
    categories: const [],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [rent, netflix, pay, yen],
    rates: const {'USD': 32.0},
  );

  RecurringTotals totalsOf(Ledger l) =>
      RecurringTotals(LedgerRecurring(l), today: l.today);

  test('what is still to come counts spending not settled, foreign at '
      'today\'s rate', () {
    final l = book();
    final day1 = DateTime.utc(2026, 10, 1);
    final day5 = DateTime.utc(2026, 10, 5);
    final plan = {
      1: [Due(rent, day1, null)],
      5: [Due(netflix, day5, null), Due(pay, day5, null)],
    };
    // 12,000 + US$15.00 x 32 = 480: 12,480; the salary is income.
    expect(totalsOf(l).toCome(plan), 12480);
    final settled = {
      1: [Due(rent, day1, null, skipped: true)],
      5: [Due(netflix, day5, null)],
    };
    expect(totalsOf(l).toCome(settled), 480);
    // A day's spending, its income apart (R87-4): 480, and 50,000.
    expect(totalsOf(l).onDay(plan[5]!, income: false), 480);
    expect(totalsOf(l).onDay(plan[5]!, income: true), 50000);
  });

  test('a year of each spending item; one with no rate is left out of the '
      'rows (review 81 #1) and named', () {
    final totals = totalsOf(book());
    // Rent 12,000 x 12 = 144,000; Netflix 480 x 12 = 5,760.
    expect(totals.yearlyRows, [(rent, 144000), (netflix, 5760)]);
    expect(totals.yearly, 149760);
    expect(totals.unrated, [yen]);
  });

  group('review 67', () {
    Ledger book(List<Recurring> r, {Map<String, double> rates = const {}}) =>
        Ledger(
          today: DateTime.utc(2026, 12, 1),
          accounts: const [
            Account('bank', '銀行', AccountKind.bank, 0),
            Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
          ],
          categories: const [],
          entries: const [],
          holdings: const [],
          budgets: const [],
          recurring: r,
          rates: rates,
        );
    RecurringTotals totalsOf(Ledger l) =>
        RecurringTotals(LedgerRecurring(l), today: l.today);

    test('1 (R67-3): 固定支出/年 and 本月合計 leave out the days let go', () {
      final nf = Recurring(
        id: 'nf',
        name: 'Netflix',
        amount: 390,
        day: 5,
        account: 'bank',
        category: '娛樂',
        start: DateTime.utc(2026, 1, 5),
        skipped: {DateTime.utc(2026, 12, 5), DateTime.utc(2027, 1, 5)},
      );
      final l = book([nf]);
      final t = totalsOf(l);
      final plan = monthPlan(LedgerRecurring(l), 2026, 12);
      expect(t.toCome(plan), 0);
      expect(t.yearly, 390 * 10);
      expect(t.thisMonth(income: false), 0);
    });

    test('5: unrated is an item with no rate, not one worth NT\$0', () {
      Recurring usd(String id, int amount) => Recurring(
        id: id,
        name: id,
        amount: amount,
        day: 5,
        account: 'usd',
        category: '娛樂',
        start: DateTime.utc(2026, 1, 5),
      );
      expect(totalsOf(book([usd('a', 1000)])).unrated.length, 1);
      // US$0.01 at 0.01 is worth less than NT$1: rated all the same.
      expect(
        totalsOf(book([usd('b', 1)], rates: {'USD': 0.01})).unrated,
        isEmpty,
      );
    });
  });
}
