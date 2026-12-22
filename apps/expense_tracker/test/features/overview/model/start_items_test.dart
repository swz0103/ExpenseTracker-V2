// N2 (2026-12-20): what 開始使用 says is done is read off the book and the
// backup settings, and only a new book is told how to start.
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form.dart';
import 'package:expense_tracker/src/features/overview/model/start_items.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart' show newLedger;

void main() {
  Map<StartItem, bool> of(Ledger ledger, {bool? backupOn = false}) =>
      startItems(
        entries: ledger.entries,
        accounts: ledger.accounts,
        budgets: ledger.budgets,
        backupOn: backupOn,
      );

  Entry spent(DateTime day) => Entry(
    id: 'e1',
    date: day,
    type: EntryType.expense,
    amount: 120,
    account: 'cash',
    category: '飲食',
  );

  test('a new book has nothing done, in the order it is set up', () {
    expect(of(newLedger()), {
      StartItem.entry: false,
      StartItem.accounts: false,
      StartItem.backup: false,
      StartItem.budget: false,
    });
    expect(of(newLedger()).keys, StartItem.values);
  });

  test('an entry, a balance and a budget are each done once kept, and not '
      'once taken away again', () {
    final ledger = newLedger();
    final entry = spent(ledger.today);
    ledger.entryCommands.add(entry);
    expect(of(ledger)[StartItem.entry], isTrue);
    expect(of(ledger)[StartItem.accounts], isFalse);
    ledger.budgetCommands.setBudget(allSpending, 20000);
    expect(of(ledger)[StartItem.budget], isTrue);
    ledger.budgetCommands.removeBudget(allSpending);
    expect(of(ledger)[StartItem.budget], isFalse);
    ledger.entryCommands.removeAll({entry.id});
    expect(of(ledger)[StartItem.entry], isFalse);
  });

  test('a budget of one category is a budget', () {
    final ledger = newLedger();
    ledger.budgetCommands.setBudget(
      ledger.categories.forEntries(income: false).first.name,
      3000,
    );
    expect(of(ledger)[StartItem.budget], isTrue);
  });

  group('設定常用帳戶 is done once the accounts are the person\'s own', () {
    test('a balance set on one the book came with', () {
      final ledger = newLedger();
      final form = AccountForm(ledger, old: ledger.account('bank'))
        ..balance = '52000';
      expect(form.save(), isTrue);
      expect(balanceSet(ledger.accounts, ledger.entries), isTrue);
      expect(of(ledger)[StartItem.accounts], isTrue);
    });

    test('one renamed', () {
      final ledger = newLedger();
      ledger.accountCommands.updateAccount(
        ledger.account('bank').copyWith(name: '薪轉戶'),
      );
      expect(balanceSet(ledger.accounts, ledger.entries), isFalse);
      expect(of(ledger)[StartItem.accounts], isTrue);
    });

    test('a card added', () {
      final ledger = newLedger();
      ledger.accountCommands.addAccount(
        const Account('card', '刷卡', AccountKind.card, 0),
      );
      expect(of(ledger)[StartItem.accounts], isTrue);
    });

    test('not by a person owing, whom nothing is paid from', () {
      final ledger = newLedger();
      ledger.accountCommands.addAccount(
        const Account('amy', 'Amy', AccountKind.receivable, 0),
      );
      expect(of(ledger)[StartItem.accounts], isFalse);
    });

    test('the accounts a book is made with are not the person\'s own', () {
      final ledger = Ledger(
        today: DateTime.utc(2026, 10, 4),
        accounts: starterAccounts(),
        categories: starterCategories(),
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      expect(of(ledger)[StartItem.accounts], isFalse);
    });
  });

  test('a backup that cannot be told on or off is left out, not said to be '
      'off', () {
    expect(of(newLedger(), backupOn: true)[StartItem.backup], isTrue);
    expect(
      of(newLedger(), backupOn: null).keys,
      isNot(contains(StartItem.backup)),
    );
  });

  test('a book is new with nothing recorded and for 30 days from its first '
      'entry; one in use is not', () {
    final ledger = newLedger();
    expect(isNewBook(ledger.entries, ledger.today), isTrue);
    ledger.entryCommands.add(
      spent(ledger.today.subtract(const Duration(days: 29))),
    );
    expect(isNewBook(ledger.entries, ledger.today), isTrue);
    final older = newLedger();
    older.entryCommands.add(
      spent(older.today.subtract(const Duration(days: 30))),
    );
    expect(isNewBook(older.entries, older.today), isFalse);
    final demo = demoLedger();
    expect(isNewBook(demo.entries, demo.today), isFalse);
  });
}
