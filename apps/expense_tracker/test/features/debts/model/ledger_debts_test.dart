import 'dart:math' show max;

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/debts/model/ledger_debts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_loans/feature/loans_module.dart';

import '../../../core/ledger/journal/posted_book.dart';

/// People and loans as the loans module reads them, from the book's own
/// figures (debts.dart).
void main() {
  const loan = Account(
    'car',
    '車貸',
    AccountKind.loan,
    -100000,
    principal: 120000,
  );
  const amy = Account('amy', 'Amy', AccountKind.receivable, 500);
  const cara = Account('cara', 'Cara', AccountKind.receivable, 1200);
  // Paid back more than she was lent: the book owes her 300.
  const ben = Account('ben', 'Ben', AccountKind.receivable, -300);

  Ledger book() => Ledger(
    today: DateTime.utc(2026, 10, 4),
    accounts: const [loan, amy, cara, ben],
    categories: const [],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  LedgerDebts reads(Ledger l) => LedgerDebts(
    accounts: l.accounts,
    balances: l.balanceService,
    reports: l.reportService,
  );

  test('people most owed first, what they owe, the loans and what is left', () {
    final d = reads(book());
    expect(d.peopleOwing(), ['cara', 'amy', 'ben']);
    // 1,200 + 500; Ben, owed by the book, adds nothing.
    expect(d.owedByPeople(), 1700);
    expect((d.owedFrom('amy'), d.owedFrom('ben')), (500, 0));
    expect(d.openLoans(), ['car']);
    expect((d.owedOn('car'), d.owedOnLoans()), (100000, 100000));
    // (120,000 - 100,000) / 120,000.
    expect(d.paidShare('car'), closeTo(20000 / 120000, 1e-9));
    // Amy owed 500 from the start: that row (review 58, 1).
    expect(
      [for (final (e, n) in d.owedBy('amy')) (e.id, n)],
      [('opening:amy', 500)],
    );
  });

  test('review 46, 12: 更多 shows what people owe, the positive part of '
      'the balance sheet\'s signed row of people', () async {
    final ledger = book();
    final b = await post(ledger);
    final sheet = b.reader.balanceSheet(Day.of(BusinessDate.of(ledger.today)));
    final people = sheet.rows.singleWhere(
      (r) => r.row == LoansModule.peopleRow,
    );
    final values = b.reader
        .netWorth(Day.of(BusinessDate.of(ledger.today)))
        .values;
    // Signed: 500 + 1,200 - 300 = 1,400.
    expect(people.worth, 1400);
    // Its positive part, person by person: 500 + 1,200 = 1,700.
    expect(
      people.accounts.fold(0, (sum, id) => sum + max(0, values[id] ?? 0)),
      reads(ledger).owedByPeople(),
    );
  });
}
