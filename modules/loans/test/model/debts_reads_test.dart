import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_loans/src/model/debts_reads.dart';
import 'package:shell/book.dart';

import '../support/fake_book.dart';

/// The reads the pages take; the app's own (over its book) is tested
/// with the app (`features/debts/model/ledger_debts_test.dart`). Here,
/// what a page may count on of any.
void main() {
  test('people most owed, loans open, what is owed on each', () {
    final DebtsReads reads = FakeBook(
      accounts: const [
        BookAccount(
          id: 'amy',
          name: 'Amy',
          kind: AccountKind.receivable,
          currency: 'TWD',
        ),
        BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
          principal: 1000,
        ),
      ],
      balances: {'amy': 500, 'car': -250},
    );
    expect(reads.peopleOwing(), ['amy']);
    expect(reads.openLoans(), ['car']);
    expect((reads.owedByPeople(), reads.owedOnLoans()), (500, 250));
    expect(reads.owedToPeople(), 0);
    // (1,000 - 250) / 1,000 = 0.75.
    expect(reads.paidShare('car'), 0.75);
    expect(reads.owedBy('amy'), isEmpty);
  });
}
