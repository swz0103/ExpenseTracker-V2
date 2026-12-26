import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/ledger_loans.dart';

/// A loan partly paid before the book began (A56, G10): what it is a month
/// is the bank's, and stays so once a payment is booked.
void main() {
  test('a loan entered with what is left keeps its monthly payment after '
      'one is booked', () {
    final today = DateTime.utc(2026, 12, 25);
    LoanProgress after(List<Entry> entries) {
      final ledger = Ledger(
        today: today,
        // 400,000 at 2.5% over 60 months is 7,099 a month.
        loans: const {
          'car': LoanTerms(rate: 250, months: 60, repay: LoanRepay.even),
        },
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 10000000),
          Account(
            'car',
            '車貸',
            AccountKind.loan,
            -286000,
            principal: 400000,
            dueDay: 15,
          ),
        ],
        categories: starterCategories(),
        entries: entries,
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      return LoanProgress.of(
        ledger.balanceService.loanStanding(ledger.account('car')),
      );
    }

    final paid = Entry(
      id: 'p',
      date: today,
      type: EntryType.transfer,
      amount: 6503,
      account: 'bank',
      to: 'car',
      category: transferCategory,
      fee: 596,
      feeAs: '利息',
    );
    for (final entries in [
      <Entry>[],
      [paid],
    ]) {
      final progress = after(entries);
      expect(progress.shownPlan?.first, 7099, reason: '${entries.length}');
      expect(progress.paidAhead, 0);
      // No day is said before the first payment gives the loan a start.
      expect(
        progress.nextPaymentDay,
        entries.isEmpty ? null : DateTime.utc(2027, 1, 15),
      );
    }
  });
}
