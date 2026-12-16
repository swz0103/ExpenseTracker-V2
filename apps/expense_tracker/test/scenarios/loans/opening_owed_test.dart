import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/debts/model/ledger_debts.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a person owed from the start (their account's opening balance)
/// has no known day: its row is dated today, or the first dealing, only
/// to put it last, the oldest. A person months old with no dealings once
/// said 今天借出 (R136-2, review 136's probe).
void main() {
  LedgerDebts debts(Ledger l) => LedgerDebts(
    accounts: l.accounts,
    balances: l.balanceService,
    reports: l.reportService,
  );

  test('owed from the start with no dealings: no day known', () {
    const amy = Account('amy', 'Amy', AccountKind.receivable, 500);
    final l = Ledger(
      today: DateTime.utc(2026, 12, 10),
      accounts: const [amy],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final (owed, left) = debts(l).owedBy('amy').single;
    expect(left, 500);
    expect(TransferDrafts.isOpeningOwed(owed), isTrue);
    expect(TransferDrafts.lentOn(owed), isNull);
  });

  test('owed from the start, then a sum lent today: the sum has its day, '
      'the opening none', () {
    const amy = Account('amy', 'Amy', AccountKind.receivable, 500);
    const bank = Account('bank', '銀行', AccountKind.bank, 10000);
    final today = DateTime.utc(2026, 12, 10);
    final l = Ledger(
      today: today,
      accounts: const [amy, bank],
      categories: const [],
      entries: [
        TransferDrafts.between(
          id: 'lunch',
          date: today,
          from: 'bank',
          to: 'amy',
          amount: 300,
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final owed = debts(l).owedBy('amy');
    expect(
      [for (final (e, left) in owed) (e.id, left)],
      [('lunch', 300), ('opening:amy', 500)],
    );
    expect(TransferDrafts.lentOn(owed.first.$1), today);
    expect(TransferDrafts.lentOn(owed.last.$1), isNull);
  });
}
