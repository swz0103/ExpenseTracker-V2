import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("a carried budget adds only last month's leftover", () {
    final ledger = demoLedger();
    final today = ledger.today;
    ledger.budgetCommands.setBudget('訂閱服務', 1000, carry: true);
    final budget = ledger.budgets.forCategory('訂閱服務');
    // Set this month: nothing to carry yet.
    expect(budget.since, DateTime.utc(today.year, today.month));
    expect(
      BudgetService.of(ledger.budgetSpending)
          .allowance(budget, today.year, today.month),
      1000,
    );
    // Next month adds what this month left, never less than the limit.
    final spent = BudgetService.of(ledger.budgetSpending)
        .spentAgainst(budget, today.year, today.month);
    final next = DateTime.utc(today.year, today.month + 1);
    expect(
      BudgetService.of(ledger.budgetSpending)
          .allowance(budget, next.year, next.month),
      1000 + (spent < 1000 ? 1000 - spent : 0),
    );
    // Without carry the limit stays as set.
    ledger.budgetCommands.setBudget('訂閱服務', 1000, carry: false);
    expect(
      BudgetService.of(ledger.budgetSpending)
          .allowance(ledger.budgets.forCategory('訂閱服務'), next.year, next.month),
      1000,
    );
  });

  test('a carried budget overspent last month allows its full limit, '
      'not less', () {
    final ledger = demoLedger();
    final today = ledger.today;
    ledger.budgetCommands.setBudget('訂閱服務', 1000, carry: true);
    final budget = ledger.budgets.forCategory('訂閱服務');
    final service = BudgetService.of(ledger.budgetSpending);
    final spent = service.spentAgainst(budget, today.year, today.month);
    // This month goes NT\$500 over its 1,000.
    ledger.entryCommands.add(
      Entry(
        id: 'over',
        date: today,
        type: EntryType.expense,
        amount: 1500 - spent,
        account: ledger.accounts.main,
        category: '訂閱服務',
      ),
    );
    final now = BudgetService.of(ledger.budgetSpending);
    expect(now.spentAgainst(budget, today.year, today.month), 1500);
    final next = DateTime.utc(today.year, today.month + 1);
    // Nothing is carried, and the 500 over is not taken off next month.
    expect(now.carriedIn(budget, next.year, next.month), 0);
    expect(now.allowance(budget, next.year, next.month), 1000);
  });

  test('what counts against a budget follows its kind', () {
    final ledger = demoLedger();
    final today = ledger.today;
    final (year, month) = (today.year, today.month);
    expect(
      BudgetService.of(ledger.budgetSpending)
          .spentAgainst(Budget(allSpending, 1), year, month),
      ledger.reportService.expense(year, month),
    );
    final byCategory = {
      for (final MapEntry(:key, :value)
          in ledger.reportService
              .spendingBetween(
                DateTime.utc(year, month),
                DateTime.utc(year, month + 1, 0),
              )
              .entries)
        key: value,
    };
    for (final MapEntry(:key, :value) in byCategory.entries) {
      expect(
        BudgetService.of(ledger.budgetSpending)
            .spentAgainst(Budget(key, 1), year, month),
        value,
      );
    }
  });

  test('money comes from and goes back to the first bank account', () {
    final ledger = demoLedger();
    expect(ledger.accounts.main, 'bank');
    ledger.accountCommands.updateAccount(
      ledger.account('bank').copyWith(archived: true),
    );
    expect(ledger.account(ledger.accounts.main).kind, isNot(AccountKind.card));
    expect(ledger.accounts.main, isNot('bank'));
  });

  test("a holding's day change follows the last close's change", () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 20),
      accounts: const [],
      categories: [],
      entries: const [],
      holdings: const [
        Holding(
          '2330',
          '台積電',
          shares: 1000,
          price: 1000,
          cost: 900000,
          change: 0,
        ),
        Holding('0050', '元大台灣50', shares: 10, price: 60, cost: 500, change: 0),
      ],
      budgets: const [],
      recurring: const [],
      moves: const {'2330': -5.5},
    );
    expect(ledger.holding('2330')!.change, -5500);
    expect(ledger.holding('0050')!.change, 0);
    expect(ledger.holdings.dayChange, -5500);
  });

  test("a stock whose last close is of an earlier day moved nothing on the "
      "latest: neither its row nor the book's sum has what it moved then", () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 9),
      accounts: const [],
      categories: [],
      entries: const [],
      holdings: const [
        Holding(
          '2330',
          '台積電',
          shares: 1000,
          price: 1000,
          cost: 900000,
          change: 0,
        ),
        Holding('2317', '鴻海', shares: 100, price: 200, cost: 900, change: 0),
      ],
      budgets: const [],
      recurring: const [],
      moves: const {'2330': -5.5, '2317': 9},
      quotedOn: DateTime.utc(2026, 10, 8),
      quoteDays: {
        '2330': DateTime.utc(2026, 10, 8),
        '2317': DateTime.utc(2026, 9, 26),
      },
    );
    expect(ledger.holding('2317')!.change, 0);
    expect(ledger.holdings.dayChange, -5500);
    // Of what 2330 alone was worth the day before: 1,000,000 + 5,500.
    expect(ledger.holdings.worthBeforeDay, 1005500);
    expect(ledger.holdings.lateCloses, 1);
    // Its close is still what it is valued at.
    expect(ledger.holdings.marketValue, 1020000);
  });

  test('a stock whose move no exchange told is left out of the day, and one '
      'that did not move is in it', () {
    Ledger of(Map<String, double> moves) => Ledger(
      today: DateTime.utc(2026, 12, 10),
      accounts: const [],
      categories: [],
      entries: const [],
      holdings: const [
        Holding('2330', '台積電', shares: 10, price: 2110, cost: 1, change: 0),
        Holding('2317', '鴻海', shares: 100, price: 200, cost: 900, change: 0),
      ],
      budgets: const [],
      recurring: const [],
      moves: moves,
      quotedOn: DateTime.utc(2026, 12, 10),
    );
    // 2330 goes without its dividend: 2317 alone, up 2 to 200, is the
    // day's: 200 of 19,800.
    final without = of(const {'2317': 2});
    expect(without.holdings.moveTold('2330'), isFalse);
    expect(without.holdings.moveTold('2317'), isTrue);
    expect(without.holdings.dayChange, 200);
    expect(without.holdings.worthBeforeDay, 19800);
    // It is not late: its close is of the day.
    expect(without.holdings.lateCloses, 0);
    // No move at all is a move of zero: 21,100 more the day before.
    final flat = of(const {'2317': 2, '2330': 0});
    expect(flat.holdings.moveTold('2330'), isTrue);
    expect(flat.holdings.worthBeforeDay, 40900);
  });

  test('items marked to book themselves are booked once, on their day', () {
    Recurring item(String id, int day, {bool auto = true}) => Recurring(
      id: id,
      name: id,
      amount: 1000,
      day: day,
      account: 'bank',
      category: '居家',
      auto: auto,
      start: DateTime.utc(2026, 9, day),
    );
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 50000)],
      categories: [Category('居家', 'home', 0xFF5B8DB0)],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: [
        item('rent', 1),
        item('gym', 3, auto: false),
        item('phone', 10),
      ],
    );
    expect(ledger.recurringCommands.bookDue().booked, 1);
    final rent = ledger.entries.all.single;
    expect((rent.recurring, rent.date), ('rent', DateTime.utc(2026, 10, 1)));
    expect(ledger.balanceService.balance('bank'), 49000);
    // Booked already; the gym is confirmed by hand, the phone not due.
    expect(ledger.recurringCommands.bookDue().booked, 0);
    expect(ledger.recurringService.due.map((r) => r.id), ['gym']);
  });
}
