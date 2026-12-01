import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/debts/model/debts.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form_transfer.dart'
    show feeCategoriesOf;
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/ledger/journal/posted_book.dart';

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// D131 (review 53, 1): a loan repayment's principal comes off what is
/// owed and its interest is spending under 利息; the figures follow and
/// the journal agrees.
void main() {
  Ledger book() => Ledger(
    today: DateTime.utc(2026, 10, 4),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 100000),
      Account(
        'house',
        '房貸',
        AccountKind.loan,
        -1200000,
        principal: 1200000,
        loan: LoanTerms(rate: 250, months: 120, repay: LoanRepay.even),
      ),
    ],
    categories: starterCategories(),
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  test('the composer keeps the drafted split, 利息 as the fee', () {
    final ledger = book();
    final draft = ledger.transferDrafts.repay(
      'house',
      principal: 8812,
      interest: 2500,
    );
    final form = ComposeForm(ledger, type: EntryType.transfer, draft: draft);
    expect(form.feeLabel, '利息');
    final saved = form.build();
    expect((saved.amount, saved.fee, saved.feeAs), (8812, 2500, '利息'));
    // A transfer between one's own accounts keeps its 手續費.
    form.to = 'bank';
    expect(form.feeLabel, '手續費');
  });

  test('尚欠 falls by the principal, the interest is spending, and the '
      'journal agrees', () async {
    final ledger = book();
    // A book with no 利息 yet is given it once, on the first repayment.
    expect(ledger.categories.byName('利息').id, isEmpty);
    final pay = ledger.transferDrafts.repay('house', principal: 1, interest: 1);
    final first = feeCategoriesOf(ledger.categories, ledger.entries, [
      pay,
    ], today: ledger.today);
    expect([for (final c in first) c.name], ['利息']);
    ledger.categoryCommands.addCategory(first.single);
    expect(
      feeCategoriesOf(ledger.categories, ledger.entries, [
        pay,
      ], today: ledger.today),
      isEmpty,
    );
    expect(ledger.categories.all.where((c) => c.name == '利息'), hasLength(1));
    ledger.entryCommands.add(
      ledger.transferDrafts
          .repay('house', principal: 8812, interest: 2500)
          .withId('pay'),
    );
    final balances = ledger.balanceService;
    // 1,200,000 - 8,812 = 1,191,188 still owed; not 1,200,000 - 11,312.
    expect(owedOn(balances, ledger.account('house')), 1191188);
    // The bank paid 8,812 + 2,500 = 11,312: 100,000 - 11,312 = 88,688.
    expect(balances.balance('bank'), 88688);
    final spending = ledger.reportService.spendingBetween(
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 10, 31),
    );
    expect(spending['利息'], 2500);
    expect(spending.containsKey('其他支出'), isFalse);
    // Net worth: 88,688 - 1,191,188 = -1,102,500 (= -1,100,000 - 2,500).
    expect(balances.netWorthAt(ledger.today), -1102500);
    final b = await post(ledger);
    final parity = await checkParity(
      today: figuresOf(ledger),
      reader: b.reader,
    );
    expect(parity, isA<InParity>());
  });

  test('review 76, 4: a payment with its interest apart is counted by its '
      'principal, one booked whole by the schedule\'s principal', () {
    Entry pay(String id, DateTime day, int amount, {int? interest}) => Entry(
      id: id,
      date: day,
      type: EntryType.transfer,
      amount: amount,
      account: 'bank',
      to: 'house',
      fee: interest ?? 0,
      feeAs: interest == null ? null : interestCategory,
    );
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('house', '房貸', AccountKind.loan, -1200000),
      ],
      categories: starterCategories(),
      entries: [
        pay('a', DateTime.utc(2026, 8, 4), 8812, interest: 2500),
        pay('b', DateTime.utc(2026, 9, 4), 11312),
        pay('c', DateTime.utc(2026, 12, 4), 11312),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final balances = ledger.balanceService;
    expect(balances.loanPaid('house'), [
      (day: DateTime.utc(2026, 8, 4), amount: 8812),
    ]);
    // One dated ahead is not paid yet.
    expect(balances.loanPaidWhole('house'), [
      (day: DateTime.utc(2026, 9, 4), amount: 11312),
    ]);
  });
}
