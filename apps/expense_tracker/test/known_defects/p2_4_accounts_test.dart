// Work package 2.4: accounts, cards, loans and lending stay consistent.
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form.dart';
import 'package:expense_tracker/src/features/accounts/model/reconcile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';

void main() {
  test(
    'DEB-01: a person who still owes money cannot be archived out of sight',
    () {
      final ledger = ledgerOf(
        today: day(2026, 10, 4),
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 100000),
          Account('ann', '阿安', AccountKind.receivable, 0),
        ],
        entries: [
          entryOf(
            'lend',
            day(2026, 10, 1),
            EntryType.transfer,
            5000,
            'bank',
            to: 'ann',
          ),
        ],
      );
      expect(ledger.balanceService.balance('ann'), 5000);
      expect(
        () => ledger.accountCommands.updateAccount(
          ledger.account('ann').copyWith(archived: true),
        ),
        throwsA(
          isA<RecordRefused>().having(
            (r) => r.first,
            'first issue',
            isA<ArchivedOwing>(),
          ),
        ),
      );
      // Still owed 5,000, so the person must stay visible.
      expect(ledger.account('ann').archived, isFalse);
    },
  );

  test('ACC-01: a reconciliation adjustment is not spending or income', () {
    final ledger = ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [Account('cash', '現金', AccountKind.cash, 5000)],
    );
    // The wallet holds 3,000, not the 5,000 the book says.
    final adjustment = reconcile(
      ledger.balanceService,
      ledger.account('cash'),
      3000,
      id: 'r',
      today: day(2026, 10, 4),
    )!;
    ledger.entryCommands.add(adjustment);
    expect(ledger.balanceService.balance('cash'), 3000);
    // The 2,000 gap is no spending: reports and budgets stay at 0.
    expect(ledger.reportService.expense(2026, 10), 0);
    expect(ledger.reportService.income(2026, 10), 0);
    // D154: net worth moves with the balance, and the money found the
    // other way is no income either.
    expect(ledger.balanceService.netWorth(day(2026, 10, 4)).net, 3000);
    final found = reconcile(
      ledger.balanceService,
      ledger.account('cash'),
      3500,
      id: 'f',
      today: day(2026, 10, 4),
    )!;
    ledger.entryCommands.add(found);
    expect(ledger.balanceService.balance('cash'), 3500);
    expect(ledger.reportService.income(2026, 10), 0);
    expect(ledger.reportService.expense(2026, 10), 0);
    // Marked, so a new note changes nothing it counts.
    expect(adjustment.mark, EntryMark.reconciliation);
    ledger.entryCommands.replace(
      Entry(
        id: adjustment.id,
        date: adjustment.date,
        type: adjustment.type,
        amount: adjustment.amount,
        account: adjustment.account,
        category: adjustment.category,
        note: '盤點差額',
        mark: adjustment.mark,
      ),
    );
    expect(ledger.reportService.expense(2026, 10), 0);
    expect(ledger.balanceService.balance('cash'), 3500);
  });

  test('ACC-02: changing an account\'s kind does not flip its balance', () {
    final ledger = ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 5000)],
    );
    final form = AccountForm(ledger, old: ledger.account('bank'))
      ..kind = AccountKind.card;
    form.save();
    // Holding 5,000 stays holding 5,000 (or the change is refused).
    expect(ledger.balanceService.balance('bank'), 5000);
  });

  test('ACC-02: a foreign-currency account cannot become a card', () {
    final ledger = ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [
        Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
      ],
    );
    AccountForm(ledger, old: ledger.account('usd'))
      ..kind = AccountKind.card
      ..save();
    final a = ledger.account('usd');
    expect(a.kind == AccountKind.card && a.foreign, isFalse);
  });

  test(
    'ACC-03: editing the balance of an account leaves its history alone',
    () {
      final ledger = ledgerOf(
        today: day(2026, 10, 4),
        accounts: const [Account('bank', '銀行', AccountKind.bank, 5000)],
        entries: [
          entryOf('e1', day(2026, 9, 1), EntryType.expense, 1000, 'bank'),
        ],
      );
      final form = AccountForm(ledger, old: ledger.account('bank'))
        ..balance = '9000';
      form.save();
      // Now 9,000; the balance on Aug 31 is still the 5,000 it was.
      expect(ledger.balanceService.balance('bank'), 9000);
      expect(
        ledger.balanceService.balance('bank', until: day(2026, 8, 31)),
        5000,
      );
    },
  );

  test('ACC-03 (review 51 1): typing what a card owes leaves its closed '
      'statement and the months gone by alone', () {
    final ledger = ledgerOf(
      today: day(2026, 11, 25),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('card', '卡', AccountKind.card, 0, closingDay: 10, dueDay: 25),
      ],
      entries: [
        entryOf('a', day(2026, 9, 5), EntryType.expense, 3000, 'card'),
        entryOf('b', day(2026, 10, 5), EntryType.expense, 2000, 'card'),
        entryOf('c', day(2026, 11, 20), EntryType.expense, 1000, 'card'),
      ],
    );
    final balances = ledger.balanceService;
    // Closed 11/10: 3,000 + 2,000.
    expect(ledger.statementService.statementDue(ledger.account('card')), 5000);
    final october = balances.netWorthAt(day(2026, 10, 31));
    // 6,000 owed; 7,500 typed for a 1,500 fee billed today.
    final form = AccountForm(ledger, old: ledger.account('card'))
      ..balance = '7500';
    expect(form.save(), isTrue);
    expect(balances.balance('card'), -7500);
    expect(ledger.statementService.statementDue(ledger.account('card')), 5000);
    expect(balances.netWorthAt(day(2026, 10, 31)), october);
  });

  test('LOG-06: deleting a purchase does not leave its refund as negative spending', () {
    final ledger = ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
      entries: [
        entryOf('p', day(2026, 10, 2), EntryType.expense, 5000, 'bank'),
        entryOf(
          'r',
          day(2026, 10, 3),
          EntryType.income,
          1000,
          'bank',
          refundOf: 'p',
        ),
      ],
    );
    ledger.entryCommands.remove('p');
    // The refund goes to the trash with its purchase (D127): nothing is
    // spent in October, not 1,000 below nothing.
    expect(ledger.entries.all, isEmpty);
    expect({for (final t in ledger.trash.all) t.entry.id}, {'p', 'r'});
    expect(ledger.reportService.expense(2026, 10), 0);
    expect(ledger.balanceService.balance('bank'), 1000);
  });
}
