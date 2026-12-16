import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/calc/budget_service.dart';
import 'package:ledger_budgets/calc/budget_status.dart';
import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_entries/model.dart';

import '../support/fake_book.dart';

void main() {
  test('this month has the days up to today gone; others all of theirs', () {
    final s = FakeBook().service;
    expect(s.daysGone(2026, 10), (4, 31));
    expect(s.daysGone(2026, 9), (30, 30));
  });

  test('a book has one service, the one BudgetService.of keeps (R115-3)', () {
    final book = FakeBook();
    final other = FakeBook();
    expect(identical(book.budgetService, book.budgetService), isTrue);
    expect(identical(book.budgetService, BudgetService.of(book)), isTrue);
    expect(identical(book.budgetService, other.budgetService), isFalse);
  });

  test('a budget counts all spending, its tag or its category, '
      'subcategories included (D54)', () {
    final s = FakeBook(
      entries: [
        spend('a', 100, tags: ['旅行']),
        spend('b', 40, category: '交通'),
        spend('c', 7, category: '早餐'),
      ],
    ).service;
    expect(s.spentAgainst(const Budget(allSpending, 1), 2026, 10), 147);
    expect(s.spentAgainst(const Budget('#旅行', 1), 2026, 10), 100);
    expect(s.spentOnTag('旅行', 2026, 10), 100);
    expect(s.spentAgainst(const Budget('交通', 1), 2026, 10), 40);
    expect(s.spentAgainst(const Budget('飲食', 1), 2026, 10), 107);
  });

  test('a 預定 entry, dated after today, counts against no budget until '
      'its day (D25, TST-03)', () {
    final book = FakeBook(
      entries: [
        spend('a', 100, tags: ['旅行']),
        spend('b', 40, category: '早餐'),
        // Today is 10/4: these two are 預定.
        spend('later', 1000, day: 20, tags: ['旅行']),
        spend('soon', 500, day: 5, category: '早餐'),
      ],
    );
    final s = book.service;
    expect(s.spentAgainst(const Budget(allSpending, 1), 2026, 10), 140);
    expect(s.spentAgainst(const Budget('#旅行', 1), 2026, 10), 100);
    expect(s.spentOnTag('旅行', 2026, 10), 100);
    expect(s.spentAgainst(const Budget('飲食', 1), 2026, 10), 140);
    expect(s.spentAgainst(const Budget('早餐', 1), 2026, 10), 40);
    // On 10/5 the one dated that day joins; the 20th's still waits.
    book.day = DateTime.utc(2026, 10, 5);
    expect(book.service.spentAgainst(const Budget('早餐', 1), 2026, 10), 540);
    expect(book.service.spentOnTag('旅行', 2026, 10), 100);
  });

  test('what was spent is read once while the book stays as it was '
      '(review 81 #7)', () {
    final book = FakeBook(entries: [spend('a', 100)]);
    const food = Budget('飲食', 1000);
    expect(book.service.spentAgainst(food, 2026, 10), 100);
    final reads = book.monthReads;
    expect(book.service.spentAgainst(food, 2026, 10), 100);
    expect(book.monthReads, reads);
    // Changed: read again.
    book.entries.add(spend('b', 50));
    book.changes++;
    expect(book.service.spentAgainst(food, 2026, 10), 150);
    // A new day: read again.
    book.entries.add(spend('c', 5, day: 5));
    book.day = DateTime.utc(2026, 10, 5);
    expect(book.service.spentAgainst(food, 2026, 10), 155);
  });

  test('which budgets an entry counts against', () {
    final s = FakeBook().service;
    final breakfast = spend('a', 900, category: '早餐', tags: ['家用']);
    expect(s.touches(const Budget('飲食', 1), breakfast), isTrue);
    expect(s.touches(const Budget('交通', 1), breakfast), isFalse);
    expect(s.touches(const Budget('#家用', 1), breakfast), isTrue);
    expect(s.touches(const Budget(allSpending, 1), breakfast), isTrue);
    final pay = Entry(
      id: 'p',
      date: today,
      type: EntryType.income,
      amount: 5000,
      account: 'bank',
      category: '薪資',
    );
    expect(s.touches(const Budget(allSpending, 1), pay), isFalse);
  });

  test('a saved entry is over when a budget it counts against is', () {
    final entry = spend('a', 900, category: '早餐');
    FakeBook book(List<Budget> budgets) =>
        FakeBook(entries: [entry], budgets: budgets);
    expect(book(const [Budget('飲食', 800)]).service.overAfter(entry), isTrue);
    expect(
      book(const [Budget('飲食', 1000), Budget('交通', 10)]).service
          .overAfter(entry),
      isFalse,
    );
    expect(book(const [Budget('飲食', 0)]).service.overAfter(entry), isFalse);
  });

  group('a budget counts from its since on (review 81 #2)', () {
    final october = DateTime.utc(2026, 10);
    final budgets = [
      Budget('交通', 1000, since: october),
      Budget(allSpending, 3000, since: october),
    ];
    FakeBook book() => FakeBook(
      budgets: budgets,
      entries: [
        spend('s', 4000, category: '交通', month: 9),
        spend('a', 500, category: '交通', month: 8),
        spend('o', 200, category: '交通'),
      ],
    );

    test('a month before it allows nothing and has no status', () {
      final s = book().service;
      expect(s.allowance(budgets[0], 2026, 9), 0);
      expect(s.wholeBudget(2026, 9), isNull);
      expect(s.wholeStatus(2026, 9), isNull);
      expect(s.allowance(budgets[0], 2026, 10), 1000);
      expect(s.wholeBudget(2026, 10), (spent: 200, allowed: 3000, warning: 80));
      expect(s.wholeStatus(2026, 10), const BudgetWithin(2800));
    });

    test('an entry of a month before it is never over', () {
      final b = book();
      expect(b.service.overAfter(b.byId('s')!), isFalse);
    });

    test('a carry from a month before it adds nothing', () {
      final carried = Budget('交通', 1000, carry: true, since: october);
      expect(book().service.allowance(carried, 2026, 10), 1000);
    });
  });

  test("a carried budget adds last month's leftover, never more than its "
      'limit', () {
    final s = FakeBook(
      entries: [
        spend('a', 300, month: 9),
        spend('r', 2000, month: 8, refundOf: 'gone'),
      ],
    ).service;
    const carry = Budget('飲食', 1000, carry: true);
    expect(s.allowance(carry, 2026, 10), 1700);
    // August's refunds leave September its whole limit, not more.
    expect(s.allowance(carry, 2026, 9), 2000);
    // An overspent month carries nothing.
    final over = FakeBook(entries: [spend('a', 1300, month: 9)]).service;
    expect(over.allowance(carry, 2026, 10), 1000);
    // A limit of nothing carries nothing.
    expect(s.allowance(const Budget('飲食', 0, carry: true), 2026, 10), 0);
  });

  group('the month-end forecast (D64)', () {
    test('keeps the pace so far to the end of the month', () {
      final s = FakeBook().service;
      expect(s.forecast(400, 2026, 10), 3100);
      expect(s.forecast(400, 2026, 9), 400);
    });

    test('rounds half away from zero', () {
      // 3 a day over 4 days: 3 * 31 / 4 = 23.25; 10 * 31 / 4 = 77.5.
      final s = FakeBook().service;
      expect(s.forecast(3, 2026, 10), 23);
      expect(s.forecast(10, 2026, 10), 78);
    });

    test("an earlier month's refund is not scaled; never below nothing", () {
      final book = FakeBook(
        entries: [
          spend('old', 5000, month: 9),
          spend('back', 5000, refundOf: 'old'),
          spend('gone', 100, refundOf: 'missing'),
        ],
      );
      final spent = book.expense(2026, 10);
      expect(spent, -5100);
      expect(book.service.forecast(spent, 2026, 10), 0);
      final own = FakeBook(
        entries: [
          spend('old', 500, month: 9),
          spend('back', 100, refundOf: 'old'),
          spend('now', 400),
        ],
      );
      // 400 a pace of 31/4 = 3,100, less the 100 given back.
      expect(own.service.forecast(own.expense(2026, 10), 2026, 10), 3000);
      // A negative own pace rounds away from zero, and is held at nothing.
      expect(FakeBook().service.forecast(-10, 2026, 10), 0);
    });

    test("on the month's last day the forecast is what was spent", () {
      final s = FakeBook(today: DateTime.utc(2026, 10, 31)).service;
      expect(s.forecast(400, 2026, 10), 400);
    });

    test('a refund of an earlier month dated after today is not taken off '
        'yet (D25, TST-03)', () {
      final book = FakeBook(
        entries: [
          spend('old', 500, month: 9),
          spend('back', 100, day: 20, refundOf: 'old'),
          spend('now', 400),
        ],
      );
      final spent = book.expense(2026, 10);
      expect(spent, 400);
      // 400 at a pace of 31/4 = 3,100; the refund on 10/20 not yet.
      expect(book.service.forecast(spent, 2026, 10), 3100);
    });

    test("a refund of a purchase on the month's first day is the month's "
        'own: scaled with it (TST-03)', () {
      final book = FakeBook(
        entries: [
          spend('first', 500, day: 1),
          spend('back', 100, refundOf: 'first'),
        ],
      );
      final spent = book.expense(2026, 10);
      expect(spent, 400);
      // All 400 the month's own: 400 * 31 / 4 = 3,100. Were the refund an
      // earlier month's: 500 * 31 / 4 - 100 = 3,775.
      expect(book.service.forecast(spent, 2026, 10), 3100);
    });

    test("on the month's last day refunds outweighing spending forecast "
        'nothing, as the day before does (TST-03)', () {
      FakeBook on(int day) => FakeBook(
        today: DateTime.utc(2026, 10, day),
        entries: [
          spend('old', 5000, month: 9),
          spend('back', 5000, refundOf: 'old'),
          spend('now', 300),
        ],
      );
      for (final day in [30, 31]) {
        final book = on(day);
        final spent = book.expense(2026, 10);
        expect(spent, -4700, reason: 'day $day');
        expect(book.service.forecast(spent, 2026, 10), 0, reason: 'day $day');
        final pace = book.service.pace(spent, 3000, 2026, 10) as CurrentPace;
        expect(pace.forecast, 0, reason: 'day $day');
      }
      // A month gone by: its spending, held at nothing the same way.
      expect(on(31).service.forecast(-4700, 2026, 9), 0);
      expect(on(31).service.forecast(4700, 2026, 9), 4700);
    });
  });

  group('the pace 預算管理 shows', () {
    test('this month: a day\'s allowance over the days left and the '
        'forecast from day 7', () {
      final s = FakeBook(today: DateTime.utc(2026, 10, 10)).service;
      final pace = s.pace(1000, 3100, 2026, 10) as CurrentPace;
      expect((pace.daysLeft, pace.perDay, pace.forecast), (22, 95, 3100));
      expect(pace.total, 3100);
      expect(pace.overBudget, isFalse);
      expect((s.pace(2000, 3100, 2026, 10) as CurrentPace).overBudget, isTrue);
    });

    test('day 7 is the first with a forecast (TST-03)', () {
      FakeBook on(int day) => FakeBook(today: DateTime.utc(2026, 10, day));
      expect(
        (on(6).service.pace(600, 3100, 2026, 10) as CurrentPace).forecast,
        isNull,
      );
      // 600 over 7 days: 600 * 31 / 7 = 2,657.1.
      expect(
        (on(7).service.pace(600, 3100, 2026, 10) as CurrentPace).forecast,
        2657,
      );
    });

    test('before day 7 there is no forecast; overspent leaves 0 a day', () {
      final s = FakeBook().service;
      final pace = s.pace(4000, 3000, 2026, 10) as CurrentPace;
      expect((pace.perDay, pace.forecast, pace.overBudget), (0, null, false));
      expect(BudgetService.forecastFrom, 7);
    });

    test('a month gone by: spent a day and saved', () {
      final pace = FakeBook().service.pace(3000, 4000, 2026, 9) as PastPace;
      expect((pace.days, pace.perDay, pace.saved), (30, 100, 1000));
    });
  });
}
