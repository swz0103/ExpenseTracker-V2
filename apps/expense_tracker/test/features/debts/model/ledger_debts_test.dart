import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/debts/model/ledger_debts.dart';
import 'package:flutter_test/flutter_test.dart';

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
    // The 300 Ben paid back beyond what he owed.
    expect(d.owedToPeople(), 300);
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

  test('those put away: people first, then loans, each by name, and '
      'among them no other account', () {
    final l = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('home', '房貸', AccountKind.loan, 0, archived: true),
        Account('ben', 'Ben', AccountKind.receivable, 0, archived: true),
        Account('amy', 'Amy', AccountKind.receivable, 0, archived: true),
        Account('old', '舊銀行', AccountKind.bank, 0, archived: true),
        cara,
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    expect(reads(l).archived(), ['amy', 'ben', 'home']);
    expect(reads(l).peopleOwing(), ['cara']);
  });

  test('review 46, 12: 更多 shows what people owe, the positive part of '
      'each person\'s balance', () {
    // Signed: 500 + 1,200 - 300 = 1,400; its positive part, person by
    // person: 500 + 1,200 = 1,700.
    expect(reads(book()).owedByPeople(), 1700);
  });
}
