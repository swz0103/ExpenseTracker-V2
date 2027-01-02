import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/accounts/model/reconcile.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// 對帳, 常用, a merchant's last account, and the month's pace.
void main() {
  final day = DateTime.utc(2026, 10, 20);

  Entry spend(
    String id,
    int daysAgo,
    int amount, {
    String account = 'cash',
    String category = '飲食',
    String merchant = '',
  }) => Entry(
    id: id,
    date: day.subtract(Duration(days: daysAgo)),
    type: EntryType.expense,
    amount: amount,
    account: account,
    category: category,
    merchant: merchant,
  );

  Ledger book(List<Entry> entries) => Ledger(
    today: day,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 100000),
      Account('cash', '現金', AccountKind.cash, 2000),
      Account('card', '信用卡', AccountKind.card, 0, closingDay: 25, dueDay: 10),
      Account('usd', '美元', AccountKind.bank, 10000, currency: 'USD'),
    ],
    categories: [
      Category('飲食', 'food', 0xFF5C9A83),
      Category('交通', 'car', 0xFF5B8DB0),
    ],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  group('對帳', () {
    test('less in the wallet than in the book is spending', () {
      final ledger = book([spend('a', 1, 300)]);
      final cash = ledger.account('cash');
      expect(shownBalance(ledger.balanceService, cash), 1700);
      final entry = reconcile(
        ledger.balanceService,
        cash,
        1500,
        id: ledger.newId(),
        today: ledger.today,
      )!;
      expect(entry.type, EntryType.expense);
      expect(entry.amount, 200);
      expect(entry.category, reconcileSpending);
      expect(entry.note, reconcileNote);
      expect(entry.date, day);
      ledger.entryCommands.add(entry);
      expect(ledger.balanceService.balance('cash'), 1500);
      expect(
        reconcile(
          ledger.balanceService,
          cash,
          1500,
          id: ledger.newId(),
          today: ledger.today,
        ),
        isNull,
      );
    });

    test('more in the bank than in the book is income', () {
      final ledger = book(const []);
      final entry = reconcile(
        ledger.balanceService,
        ledger.account('bank'),
        100250,
        id: ledger.newId(),
        today: ledger.today,
      )!;
      expect(entry.type, EntryType.income);
      expect(entry.amount, 250);
      expect(entry.category, reconcileIncome);
    });

    test('a card is counted by what is owed', () {
      final ledger = book([spend('a', 1, 1000, account: 'card')]);
      final card = ledger.account('card');
      expect(shownBalance(ledger.balanceService, card), 1000);
      // The bank says 1,200 is owed: 200 of spending was missed.
      final entry = reconcile(
        ledger.balanceService,
        card,
        1200,
        id: ledger.newId(),
        today: ledger.today,
      )!;
      expect(entry.type, EntryType.expense);
      expect(entry.amount, 200);
      ledger.entryCommands.add(entry);
      expect(ledger.balanceService.balance('card'), -1200);
    });

    test('an account in another currency is left alone', () {
      final ledger = book(const []);
      expect(
        reconcile(
          ledger.balanceService,
          ledger.account('usd'),
          5,
          id: ledger.newId(),
          today: ledger.today,
        ),
        isNull,
      );
    });
  });

  test('常用: alike three times in 90 days, most often first', () {
    final ledger = book([
      for (var i = 0; i < 4; i++) spend('b$i', i * 3, 65 + i, merchant: '早餐店'),
      for (var i = 0; i < 3; i++)
        spend(
          'm$i',
          i * 5,
          1280,
          account: 'card',
          category: '交通',
          merchant: '捷運',
        ),
      // Twice only, and long ago: neither is usual.
      spend('x1', 2, 500, merchant: '書店'),
      spend('x2', 4, 500, merchant: '書店'),
      for (var i = 0; i < 3; i++) spend('o$i', 100 + i, 90, merchant: '舊店'),
    ]);
    final usual = ledger.entryQueryService.usual();
    expect([for (final e in usual) e.merchant], ['早餐店', '捷運']);
    // The latest of each.
    expect(usual.first.amount, 65);
  });

  test('a merchant brings its category and account; 常用 fills the form', () {
    final ledger = book([
      spend('a', 3, 1280, account: 'card', category: '交通', merchant: '捷運'),
      spend('b', 1, 60),
    ]);
    final form = ComposeForm(ledger, type: EntryType.expense);
    // The last used.
    expect(form.account, 'cash');
    form.pickMerchant('捷運');
    expect(form.category, '交通');
    expect(form.account, 'card');

    final again = ComposeForm(ledger, type: EntryType.expense)
      ..startFrom(ledger.entries.byId('a')!);
    expect(again.amount, 1280);
    expect(again.merchant, '捷運');
    expect(again.account, 'card');
    expect(again.date, day);
  });

  test('常用 leaves what was typed and picked, and one tapped after another '
      'takes its place', () {
    final ledger = book([
      spend('a', 3, 200, category: '飲食'),
      spend('b', 3, 1280, account: 'card', category: '交通', merchant: '捷運'),
      spend('c', 3, 900, account: 'usd', merchant: '海外'),
    ]);
    Entry usual(String id) => ledger.entries.byId(id)!;

    final typed = ComposeForm(ledger, type: EntryType.expense)
      ..setAmount(500)
      ..pickAccount('bank')
      ..startFrom(usual('b'));
    expect(
      (typed.amount, typed.account, typed.merchant, typed.category),
      (500, 'bank', '捷運', '交通'),
    );
    // Its account in another currency would turn 500 into US\$5.
    typed
      ..accountPicked = false
      ..startFrom(usual('c'));
    expect((typed.amount, typed.account), (500, 'bank'));

    // A category picked stays, but for the one the chip is called by.
    final picked = ComposeForm(ledger, type: EntryType.expense)
      ..pickCategory('飲食')
      ..startFrom(usual('b'));
    expect(picked.category, '飲食');
    expect(picked.amount, 1280);
    picked.startFrom(usual('a'));
    expect((picked.amount, picked.merchant, picked.account), (200, '', 'cash'));
  });

  test('the month is heading where its pace so far takes it', () {
    final ledger = book(const []);
    // 20 of 31 days gone with 2,000 spent.
    expect(
      BudgetService.of(ledger.budgetSpending).forecast(2000, 2026, 10),
      3100,
    );
    // A month gone by is what it was.
    expect(
      BudgetService.of(ledger.budgetSpending).forecast(2000, 2026, 9),
      2000,
    );
  });
}
