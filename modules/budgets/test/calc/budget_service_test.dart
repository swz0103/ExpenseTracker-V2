import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart' show Category;
import 'package:ledger_budgets/src/calc/budget_service.dart';
import 'package:ledger_budgets/src/calc/budget_status.dart';
import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_entries/model.dart';

import '../support/fake_book.dart';

void main() {
  test('this month has the days up to today gone; others all of theirs', () {
    final s = FakeBook().service;
    expect(s.daysGone(2026, 10), (4, 31));
    expect(s.daysGone(2026, 9), (30, 30));
  });

  test('a book has one service, the one BudgetService.of keeps', () {
    final book = FakeBook();
    final other = FakeBook();
    expect(identical(book.budgetService, book.budgetService), isTrue);
    expect(identical(book.budgetService, BudgetService.of(book)), isTrue);
    expect(identical(book.budgetService, other.budgetService), isFalse);
  });

  test('a budget counts all spending, its tag or its category, '
      'subcategories included', () {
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

  test('the whole budget leaves out the categories marked, with those '
      'under them: in what is spent, its warning, its forecast and its '
      'carry; a budget of their own counts them', () {
    final categories = [
      Category('飲食', 'food', 1),
      Category('投資', 'chart', 2),
      Category('定期定額', 'chart', 3, parent: '投資'),
    ];
    final old = spend('old', 800, month: 8, category: '投資');
    final book = FakeBook(
      today: DateTime.utc(2026, 10, 10),
      categories: categories,
      entries: [
        old,
        spend('sept', 700, month: 9),
        spend('sept fund', 5000, month: 9, category: '定期定額'),
        spend('a', 1000),
        spend('fund', 6000, day: 5, category: '定期定額'),
        // 預定, not yet spent: not taken off either.
        spend('later', 900, day: 20, category: '投資'),
        // Gives back an investment of August: none of it counts.
        spend('back', 300, category: '投資', refundOf: 'old'),
      ],
      budgets: const [
        Budget(allSpending, 3000, carry: true),
        Budget('投資', 10000),
      ],
      outside: {'投資'},
    );
    final s = book.service;
    const whole = Budget(allSpending, 3000, carry: true);
    expect(s.wholeSpending(2026, 10), 1000);
    expect(s.wholeSpending(2026, 10, outside: {}), 6700);
    expect(s.spentAgainst(whole, 2026, 10), 1000);
    expect(s.spentAgainst(const Budget('投資', 10000), 2026, 10), 5700);
    // September spent 700 of 3,000: 2,300 comes over.
    expect(s.allowance(whole, 2026, 10), 5300);
    expect(s.wholeStatus(2026, 10), const BudgetWithin(4300));
    expect(
      s.allowanceAsSet(
        whole,
        2026,
        10,
        limit: 3000,
        carry: true,
        outside: const {},
      ),
      3000,
    );
    // 1,000 in ten days of thirty-one: the investment scales nothing.
    expect(s.forecast(1000, 2026, 10), 3100);
    expect(s.touches(whole, book.byId('fund')!), isFalse);
    expect(s.touches(whole, book.byId('a')!), isTrue);
    expect(s.touches(const Budget('投資', 1), book.byId('fund')!), isTrue);
    expect(s.overAfter(book.byId('fund')!), isFalse);
    expect(s.besideSpendingOn(DateTime.utc(2026, 10, 5)), -6000);
    expect(s.besideSpendingOn(DateTime.utc(2026, 10, 2)), 300);
  });

  test('投資買進 counts what was bought with its fee, no sale and no '
      'spending; the whole budget counts none of it', () {
    const investing = Budget(allInvesting, 10000, carry: true);
    final book = FakeBook(
      entries: [
        trade('sept', 7000, month: 9, fee: 20),
        trade('buy', 9000, fee: 12),
        trade('more', 3000, day: 4, fee: 1),
        trade('sale', 5000, day: 3, fee: 7, type: EntryType.sell),
        trade('dividend', 800, type: EntryType.dividend),
        // 預定, not yet paid.
        trade('later', 400, day: 20),
        // A category of the person's own called 投資 is spending.
        spend('own', 600, category: '投資'),
      ],
      budgets: const [Budget(allSpending, 1000), investing],
    );
    final s = book.service;
    expect(s.investedIn(2026, 10), 12013);
    expect(s.spentAgainst(investing, 2026, 10), 12013);
    expect(s.spentAgainst(const Budget('投資', 1), 2026, 10), 600);
    expect(s.wholeSpending(2026, 10), 600);
    // September bought 7,020 of 10,000: 2,980 comes over.
    expect(s.allowance(investing, 2026, 10), 12980);
    expect(s.touches(investing, book.byId('buy')!), isTrue);
    expect(s.touches(investing, book.byId('sale')!), isFalse);
    expect(s.touches(investing, book.byId('own')!), isFalse);
    const whole = Budget(allSpending, 1);
    expect(s.touches(whole, book.byId('buy')!), isFalse);
  });

  test('the whole budget counts what was bought when asked to: in what is '
      'used, carried and told over, never scaled by the days', () {
    const whole = Budget(allSpending, 20000, carry: true, investing: true);
    final book = FakeBook(
      today: DateTime.utc(2026, 10, 10),
      entries: [
        spend('sept', 1000, month: 9),
        trade('sept buy', 7000, month: 9, fee: 20),
        spend('a', 1000),
        spend('out', 400, category: '交通'),
        trade('buy', 9000, fee: 12),
        trade('sale', 5000, fee: 7, type: EntryType.sell),
        // 預定, not yet paid.
        trade('later', 400, day: 20),
      ],
      budgets: const [whole],
      outside: {'交通'},
    );
    final s = book.service;
    expect(s.wholeSpending(2026, 10), 10012);
    expect(s.wholeSpending(2026, 10, investing: false), 1000);
    expect(s.wholeSpending(2026, 10, outside: {}), 10412);
    expect(s.spentAgainst(whole, 2026, 10), 10012);
    // September: 1,000 and 7,020 of 20,000; 11,980 comes over.
    expect(s.allowance(whole, 2026, 10), 31980);
    int asSet({required bool investing}) => s.allowanceAsSet(
      whole,
      2026,
      10,
      limit: 20000,
      carry: true,
      investing: investing,
    );
    expect(asSet(investing: true), 31980);
    expect(asSet(investing: false), 39000);
    // 1,000 in ten days of thirty-one comes to 3,100; the shares stay.
    expect(s.forecast(10012, 2026, 10), 3100 + 9012);
    expect(s.touches(whole, book.byId('buy')!), isTrue);
    expect(s.touches(whole, book.byId('sale')!), isFalse);
    expect(s.touches(whole, book.byId('out')!), isFalse);
    expect(s.besideSpendingOn(DateTime.utc(2026, 10, 2)), 9012 - 400);
    expect(s.besideSpendingOn(DateTime.utc(2026, 10, 3)), 0);
    // Without 交通 left out, the shares alone.
    book.outside = const {};
    expect(s.besideSpendingOn(DateTime.utc(2026, 10, 2)), 9012);
  });

  test('a purchase puts the whole budget over only when it counts it', () {
    bool over({required bool investing}) {
      final book = FakeBook(
        entries: [trade('buy', 9000)],
        budgets: [Budget(allSpending, 8999, investing: investing)],
      );
      return book.service.overAfter(book.byId('buy')!);
    }

    expect(over(investing: true), isTrue);
    expect(over(investing: false), isFalse);
  });

  group('how much more than the whole budget its limits come to', () {
    int over(
      List<Budget> budgets, {
      Set<String> outside = const {},
      Map<String, int> limits = const {},
      bool? investing,
      int month = 10,
    }) => FakeBook(
      budgets: budgets,
      outside: outside,
    ).service.overAllotted(2026, month, limits: limits, investing: investing);

    test('by the sum of the limits; nothing when they fit, or with no '
        'whole budget', () {
      const limits = [Budget('飲食', 2000), Budget('交通', 1500)];
      expect(over(const [Budget(allSpending, 3000), ...limits]), 500);
      expect(over(const [Budget(allSpending, 3500), ...limits]), 0);
      expect(over(const [Budget(allSpending, 9000), ...limits]), 0);
      expect(over(const [Budget(allSpending, 0), ...limits]), 0);
      expect(over(limits), 0);
    });

    test('each part of the spending once: not a tag, nor a category under '
        'one with a limit, nor one left out', () {
      const whole = Budget(allSpending, 1000);
      expect(over(const [whole, Budget('#旅行', 5000)]), 0);
      expect(over(const [whole, Budget('早餐', 1200)]), 200);
      expect(over(const [whole, Budget('早餐', 1200), Budget('飲食', 1100)]), 100);
      // 飲食's limit taken off, 早餐 stands for itself.
      expect(over(const [whole, Budget('早餐', 1200), Budget('飲食', 0)]), 200);
      expect(over(const [whole, Budget('飲食', 1200)], outside: {'飲食'}), 0);
      expect(over(const [whole, Budget('早餐', 1200)], outside: {'飲食'}), 0);
    });

    test('投資買進 only when the whole budget counts it', () {
      List<Budget> budgets({required bool investing}) => [
        Budget(allSpending, 1000, investing: investing),
        const Budget(allInvesting, 1500),
      ];
      expect(over(budgets(investing: false)), 0);
      expect(over(budgets(investing: true)), 500);
      expect(over(budgets(investing: false), investing: true), 500);
      expect(over(budgets(investing: true), investing: false), 0);
    });

    test('by the limits of the month, without what is carried in, and as a '
        'form has them', () {
      final budgets = [
        const Budget(allSpending, 1000, carry: true),
        Budget(
          '飲食',
          1400,
          since: DateTime.utc(2026, 9),
          earlier: [BudgetStep(DateTime.utc(2026, 10), 1100)],
        ),
      ];
      expect(over(budgets), 400);
      expect(over(budgets, month: 9), 100);
      expect(over(budgets, month: 8), 0, reason: 'not set yet');
      expect(over(budgets, limits: {'飲食': 900}), 0);
      expect(over(budgets, limits: {'飲食': 0, '交通': 1200}), 200);
      expect(over(budgets, limits: {allSpending: 1300}), 100);
    });
  });

  test('a purchase that puts 投資買進 over is over; a sale never is', () {
    FakeBook book(int limit) => FakeBook(
      entries: [
        trade('buy', 9000, fee: 12),
        trade('sale', 5000, type: EntryType.sell),
      ],
      // 飲食 is over nothing: a purchase does not touch it.
      budgets: [const Budget('飲食', 1), Budget(allInvesting, limit)],
    );
    bool over(int limit, String id) {
      final b = book(limit);
      return b.service.overAfter(b.byId(id)!);
    }

    expect(over(9011, 'buy'), isTrue);
    expect(over(9012, 'buy'), isFalse);
    expect(over(1, 'sale'), isFalse);
  });

  test('a split is left out of the whole budget by its parts', () {
    final split = Entry(
      id: 's',
      date: DateTime.utc(2026, 10, 2),
      type: EntryType.expense,
      amount: 900,
      account: 'bank',
      category: '飲食',
      parts: const [('飲食', 300), ('交通', 600)],
    );
    final s = FakeBook(entries: [split], outside: {'交通'}).service;
    expect(s.wholeSpending(2026, 10), 300);
    expect(s.touches(const Budget(allSpending, 1), split), isTrue);
  });

  test('a 預定 entry, dated after today, counts against no budget until '
      'its day', () {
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

  test('what was spent is read once while the book stays as it was', () {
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

  test("a tag's budget is touched by spending under it alone: no income and "
      'no purchase of shares', () {
    const tagged = ['家用'];
    final bought = trade('buy', 9000, tags: tagged);
    final paid = trade('dividend', 500, type: EntryType.dividend, tags: tagged);
    const home = Budget('#家用', 100);
    final s = FakeBook(
      entries: [
        spend('over', 900, tags: tagged),
        bought,
        paid,
      ],
      budgets: const [home],
    ).service;
    expect(s.touches(home, bought), isFalse);
    expect(s.touches(home, paid), isFalse);
    // Over already, but not by the shares.
    expect(s.overAfter(bought), isFalse);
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

  group('a budget counts from its since on', () {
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

  test('a carry turned on this month changes no month before', () {
    final s = FakeBook(entries: [spend('a', 300, month: 9)]).service;
    final turned = Budget(
      '飲食',
      1000,
      carry: true,
      carryTurns: [DateTime.utc(2026, 10)],
    );
    // October takes September's 700; September stays at its limit.
    expect(s.allowance(turned, 2026, 10), 1700);
    expect(s.allowance(turned, 2026, 9), 1000);
    expect(s.carriedIn(turned, 2026, 9), 0);
  });

  group('the month-end forecast', () {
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

    test('more given back than spent takes off the shares bought, rounded '
        'away from zero', () {
      final book = FakeBook(
        entries: [trade('buy', 9000)],
        budgets: const [Budget(allSpending, 1, investing: true)],
      );
      // -10 at a pace of 31/4 = -77.5.
      expect(book.service.forecast(8990, 2026, 10), 9000 - 78);
    });

    test("on the month's last day the forecast is what was spent", () {
      final s = FakeBook(today: DateTime.utc(2026, 10, 31)).service;
      expect(s.forecast(400, 2026, 10), 400);
    });

    test('a refund of an earlier month dated after today is not taken off '
        'yet', () {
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
        'own: scaled with it', () {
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
        'nothing, as the day before does', () {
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

    test('day 7 is the first with a forecast', () {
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

    test('a month gone by: spent a day rounded, never below nothing', () {
      PastPace past(int spent) =>
          FakeBook().service.pace(spent, 4000, 2026, 9) as PastPace;
      // 2,999 / 30 = 99.97: 100 a day, as the forecast rounds.
      expect(past(2999).perDay, 100);
      expect(past(2984).perDay, 99);
      // Refunds above spending: nothing a day, and all of it saved.
      expect((past(-4700).perDay, past(-4700).saved), (0, 8700));
    });
  });

  group('touches is what spentAgainst counts', () {
    // A transfer's fee is spending (Entry.spending), under the fee's
    // category (spendingParts): the total, a tag and that category's
    // budget all count it, and a save that puts one over says so.
    final fee = Entry(
      id: 't',
      date: DateTime.utc(2026, 10, 3),
      type: EntryType.transfer,
      amount: 10000,
      account: 'bank',
      to: 'other',
      fee: 300,
      tags: const ['旅行'],
    );
    FakeBook book(List<Budget> budgets) =>
        FakeBook(entries: [spend('a', 900), fee], budgets: budgets);

    test('a transfer fee counts against the total, its tag and the fee '
        "category's budget, and touches each", () {
      final s = book(const []).service;
      final budgets = [
        const Budget(allSpending, 1),
        const Budget('#旅行', 1),
        Budget(feeCategory, 1),
      ];
      expect(
        [for (final b in budgets) s.spentAgainst(b, 2026, 10)],
        [1200, 300, 300],
      );
      expect([for (final b in budgets) s.touches(b, fee)], everyElement(true));
      expect(s.touches(const Budget('飲食', 1), fee), isFalse);
    });

    test('a fee that puts the total over is over', () {
      expect(
        book(const [Budget(allSpending, 1000)]).service.overAfter(fee),
        isTrue,
      );
      expect(book(const [Budget('#旅行', 100)]).service.overAfter(fee), isTrue);
      expect(
        book(const [Budget(allSpending, 5000)]).service.overAfter(fee),
        isFalse,
      );
    });

    test('a reconciliation spends nothing and touches nothing', () {
      final adjust = Entry(
        id: 'r',
        date: today,
        type: EntryType.expense,
        amount: 500,
        account: 'bank',
        category: '飲食',
        mark: EntryMark.reconciliation,
      );
      final b = FakeBook(
        entries: [spend('a', 900), adjust],
        budgets: const [Budget(allSpending, 1000), Budget('飲食', 100)],
      );
      expect(b.service.spentAgainst(const Budget('飲食', 1), 2026, 10), 900);
      expect(b.service.touches(const Budget(allSpending, 1), adjust), isFalse);
      expect(b.service.touches(const Budget('飲食', 1), adjust), isFalse);
      expect(b.service.overAfter(adjust), isFalse);
    });

    test('a refund puts nothing over, whatever it leaves', () {
      final refund = spend('r', 100, refundOf: 'a');
      final b = FakeBook(
        entries: [spend('a', 900), refund],
        budgets: const [Budget('飲食', 500)],
      );
      expect(b.service.touches(const Budget('飲食', 1), refund), isTrue);
      expect(b.service.overAfter(refund), isFalse);
    });

    test('for any entry and budget: touched exactly when what it adds to '
        'the budget is not nothing', () {
      // The agreement held over every kind of entry the book has: an
      // entry touches a budget when the book without it counts another
      // amount against the budget.
      final entries = [
        spend('a', 900, category: '早餐', tags: ['旅行']),
        spend('b', 40, category: '交通'),
        spend('c', 70, refundOf: 'a'),
        fee,
        Entry(
          id: 'p',
          date: today,
          type: EntryType.income,
          amount: 5000,
          account: 'bank',
          category: '薪資',
        ),
        Entry(
          id: 'x',
          date: today,
          type: EntryType.expense,
          amount: 600,
          account: 'bank',
          category: '飲食',
          parts: const [('早餐', 200), ('交通', 400)],
          tags: const ['家用'],
        ),
        Entry(
          id: 'r',
          date: today,
          type: EntryType.expense,
          amount: 30,
          account: 'bank',
          category: '交通',
          mark: EntryMark.reconciliation,
        ),
        Entry(
          id: 'm',
          date: today,
          type: EntryType.transfer,
          amount: 2000,
          account: 'bank',
          to: 'loan',
          fee: 120,
          feeAs: '利息',
        ),
      ];
      final budgets = [
        const Budget(allSpending, 1),
        const Budget('飲食', 1),
        const Budget('早餐', 1),
        const Budget('交通', 1),
        const Budget('利息', 1),
        Budget(feeCategory, 1),
        const Budget('#旅行', 1),
        const Budget('#家用', 1),
      ];
      final all = FakeBook(entries: entries).service;
      for (final e in entries) {
        final without = FakeBook(
          entries: [
            for (final o in entries)
              if (o.id != e.id) o,
          ],
        ).service;
        for (final b in budgets) {
          final adds =
              all.spentAgainst(b, 2026, 10) - without.spentAgainst(b, 2026, 10);
          expect(
            all.touches(b, e),
            adds != 0,
            reason: '${e.id} on ${b.category} adds $adds',
          );
        }
      }
    });
  });

  group('one reading of what a budget allows', () {
    // September left 500 of 1000; October spent 1200 of 1000 + 500.
    final book = FakeBook(
      entries: [spend('s', 500, month: 9), spend('o', 1200)],
      budgets: const [
        Budget('飲食', 1000, carry: true),
        Budget('交通', 0),
        Budget(allSpending, 3000),
      ],
    );
    final s = book.service;
    const food = Budget('飲食', 1000, carry: true);

    test('what was carried in is the allowance over the limit', () {
      expect(s.allowance(food, 2026, 10), 1500);
      expect(s.carriedIn(food, 2026, 10), 500);
      expect(s.carriedIn(const Budget('飲食', 1000), 2026, 10), 0);
      final later = Budget(
        '飲食',
        1000,
        carry: true,
        since: DateTime.utc(2026, 11),
      );
      expect(s.carriedIn(later, 2026, 10), 0);
    });

    test('the form reads the allowance as it will be saved', () {
      expect(
        s.allowanceAsSet(food, 2026, 10, limit: 1000, carry: true),
        s.allowance(food, 2026, 10),
      );
      expect(s.allowanceAsSet(food, 2026, 10, limit: 2000, carry: true), 2500);
      expect(s.allowanceAsSet(food, 2026, 10, limit: 1000, carry: false), 1000);
      expect(s.allowanceAsSet(food, 2026, 10, limit: 0, carry: true), 0);
    });

    test('the lines are the budgets that allow something, in order', () {
      final lines = s.lines(2026, 10);
      expect([for (final l in lines) l.budget.category], ['飲食', allSpending]);
      expect(
        [for (final l in lines) (l.spent, l.allowance)],
        [(1200, 1500), (1200, 3000)],
      );
      // Over what came over too: not full, as the page's square is not.
      expect(lines.first.filled, closeTo(0.8, 1e-9));
    });

    test('a bar fills from nothing to all of it', () {
      expect(barShare(0, 0), 0);
      expect(barShare(500, 0), 0);
      expect(barShare(-100, 1000), 0);
      expect(barShare(250, 1000), 0.25);
      expect(barShare(1500, 1000), 1);
    });
  });

  group('what a day may take of the month (今天還能花)', () {
    test('what is left before it over the days left, less what it took', () {
      // 20,000 with 12,000 spent by yesterday and ten days left: 800 a day.
      final day = dayShare(
        allowance: 20000,
        before: 12000,
        spent: 300,
        daysLeft: 10,
      );
      expect((day.share, day.spent, day.left), (800, 300, 500));
    });

    test('a share is whole, never more than is there', () {
      final day = dayShare(allowance: 100, before: 0, spent: 0, daysLeft: 3);
      expect((day.share, day.left), (33, 33));
    });

    test('more than its share, and refunds above spending', () {
      expect(
        dayShare(allowance: 1000, before: 0, spent: 150, daysLeft: 10).left,
        -50,
      );
      expect(
        dayShare(allowance: 1000, before: 0, spent: -50, daysLeft: 10).left,
        150,
      );
    });

    test('a month already spent leaves nothing, not less than nothing', () {
      final day = dayShare(
        allowance: 1000,
        before: 1400,
        spent: 20,
        daysLeft: 4,
      );
      expect((day.share, day.left), (0, -20));
    });
  });
}
