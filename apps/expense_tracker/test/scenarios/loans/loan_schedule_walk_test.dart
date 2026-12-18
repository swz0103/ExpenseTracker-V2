/// A year of a loan with interest, paid month by month as the loan
/// page's 記一筆還款 drafts it: each month's interest is worked out on
/// what is still owed, so the split, the balance and the interest left
/// to pay follow the amortisation table a bank prints.
library;

import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form_transfer.dart'
    show feeCategoriesOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/ledger_loans.dart' show LoanProgress;
import 'package:ledger_loans/testing.dart' show progressOf;

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// NT$120,000 at 2.5% a year over 12 months, 本息平均, worked out by
/// hand: the level payment is 120,000 x r / (1 - (1 + r)^-12) with
/// r = 0.025 / 12, 10,136 rounded; each month's interest is what is
/// still owed x r, rounded half up; the last month pays off the rest.
/// Each row: (interest, principal, still owed after it).
const _table = [
  (250, 9886, 110114),
  (229, 9907, 100207),
  (209, 9927, 90280),
  (188, 9948, 80332),
  (167, 9969, 70363),
  (147, 9989, 60374),
  (126, 10010, 50364),
  (105, 10031, 40333),
  (84, 10052, 30281),
  (63, 10073, 20208),
  (42, 10094, 10114),
  (21, 10114, 0),
];

void main() {
  test('paid each month by the drafted split, the loan follows the '
      'amortisation table: interest on what is still owed', () {
    var now = DateTime.utc(2026, 11, 4);
    final ledger = Ledger(
      today: now,
      clock: () => now,
      loans: {
        'house': LoanTerms(
          rate: 250,
          months: 12,
          repay: LoanRepay.even,
          start: DateTime.utc(2026, 11, 4),
        ),
      },
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 500000),
        Account('house', '房貸', AccountKind.loan, -120000, principal: 120000),
      ],
      categories: starterCategories(),
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    int owed() => -ledger.balanceService.balance('house');
    LoanProgress progress() =>
        progressOf(LedgerBook(ledger).account('house'), owed(), ledger.today);

    var paidInterest = 0;
    for (var k = 1; k <= _table.length; k++) {
      final (interest, principal, after) = _table[k - 1];
      final now_ = progress();
      // The interest still to pay over the rest of the term, as the
      // loan's page plans it: the table's rows from this month on.
      final left = [for (final row in _table.skip(k - 1)) row.$1]
          .fold(0, (a, b) => a + b);
      expect(now_.plan?.interest, left, reason: 'month $k: interest left');
      // The month after this one is charged on what this one leaves.
      if (k < _table.length) {
        expect(
          now_.schedule?[1].interest,
          _table[k].$1,
          reason: 'month ${k + 1}: interest on what month $k leaves',
        );
      }
      final period = now_.thisPeriod!;
      expect(
        (period.interest, period.principal),
        (interest, principal),
        reason: 'month $k: the drafted split',
      );
      final form = ComposeForm(
        ledger,
        type: EntryType.transfer,
        draft: ledger.transferDrafts.repay(
          'house',
          principal: period.principal,
          interest: period.interest,
          period: now_.knownNextPeriod,
        ),
      );
      // The composer gives the book 利息 with its first repayment.
      for (final made in feeCategoriesOf(
        ledger.categories,
        ledger.entries,
        form.buildAll(),
        today: ledger.today,
      )) {
        ledger.categoryCommands.addCategory(made);
      }
      ledger.entryCommands.save(form.buildAll());
      paidInterest += interest;
      expect(owed(), after, reason: 'month $k: still owed');
      now = DateTime.utc(now.year, now.month + 1, 4);
      ledger.checkDay();
    }
    expect(paidInterest, 1631);
    final spending = ledger.reportService.spendingBetween(
      DateTime.utc(2026, 11, 1),
      DateTime.utc(2027, 11, 30),
    );
    expect(spending['利息'], 1631);
    // 500,000 - (120,000 + 1,631) left the bank.
    expect(ledger.balanceService.balance('bank'), 378369);
  });
}
