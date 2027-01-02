import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/import_export/model/ledger_imports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/ledger_import_export.dart' hide addImport;
import 'package:ledger_loans/ledger_loans.dart';

// A loan's repayments and a friend's paybacks, exported and read back into
// a book of the same accounts: the loan stands where it stood, and the
// friend owes what they owed.

Ledger _book([List<Entry> entries = const []]) => Ledger(
  today: DateTime.utc(2026, 12, 31),
  entries: entries,
  holdings: const [],
  budgets: const [],
  recurring: const [],
  loans: {
    'car': LoanTerms(
      rate: 250,
      months: 60,
      repay: LoanRepay.even,
      start: DateTime.utc(2026, 7, 15),
    ),
  },
  accounts: const [
    Account('bank', '銀行', AccountKind.bank, 1000000),
    Account(
      'car',
      '車貸',
      AccountKind.loan,
      -400000,
      principal: 400000,
      dueDay: 15,
    ),
    Account('friend', '朋友', AccountKind.receivable, 0),
  ],
  categories: starterCategories(),
);

Ledger _readBack(Ledger from) {
  final to = _book();
  final found = importCsv(
    importBookOf(to),
    toCsv(from.accounts.resolve, from.entries.all),
    fallback: 'bank',
  );
  expect(found.problems, isEmpty);
  addImport(to.entryCommands, found);
  return to;
}

void main() {
  test('a repayment of several periods still pays them', () {
    Entry repay(int month, int principal, int interest, int period) =>
        TransferDrafts.between(
          id: 'r$period',
          date: DateTime.utc(2026, month, 15),
          from: 'bank',
          to: 'car',
          amount: principal,
          fee: interest,
          feeAs: interestCategory,
          loanPeriod: period,
        );
    final from = _book([
      for (var n = 0; n < 5; n++) repay(7 + n, 6266, 833, n + 1),
      repay(12, 26700, 2800, 9),
    ]);
    final back = _readBack(from);
    for (final book in [from, back]) {
      final progress = LoanProgress.of(
        book.balanceService.loanStanding(book.account('car')),
      );
      expect(
        (progress.periodsPaid, progress.nextPaymentDay),
        (9, DateTime.utc(2027, 4, 15)),
      );
    }
  });

  test('a payback still goes to the sum it was ticked against', () {
    final from = _book([
      for (final (id, day, amount) in [('l1', 1, 300), ('l2', 2, 500)])
        TransferDrafts.between(
          id: id,
          date: DateTime.utc(2026, 11, day),
          from: 'bank',
          to: 'friend',
          amount: amount,
        ),
      Entry(
        id: 'b1',
        date: DateTime.utc(2026, 11, 3),
        type: EntryType.transfer,
        amount: 500,
        account: 'friend',
        to: 'bank',
        category: transferCategory,
        settles: const ['l2'],
      ),
    ]);
    for (final book in [from, _readBack(from)]) {
      expect(
        [
          for (final (e, left) in book.reportService.owedBy('friend'))
            (e.id, left),
        ],
        [('l1', 300)],
      );
    }
  });
}
