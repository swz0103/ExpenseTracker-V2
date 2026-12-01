import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form_transfer.dart'
    show feeCategoriesOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/calc/loan_plan.dart';
import 'package:ledger_loans/calc/loan_progress.dart';

import '../../core/ledger/journal/posted_book.dart';

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

Entry paidFor(String id, int day, int amount) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.transfer,
  amount: amount,
  account: 'bank',
  to: 'ann',
  category: transferCategory,
);

Ledger loanBook({List<Category>? cats, List<Entry> entries = const []}) =>
    Ledger(
      today: DateTime.utc(2026, 10, 4),
      loans: const {
        'house': LoanTerms(rate: 250, months: 120, repay: LoanRepay.even),
      },
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 0),
        Account('house', '房貸', AccountKind.loan, -1200000, principal: 1200000),
      ],
      categories: cats ?? starterCategories(),
      entries: entries,
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );

void saveForm(Ledger l, ComposeForm form) {
  final made = form.buildAll();
  l.entryCommands.save(
    made,
    replacing: form.openedIds,
    adding: feeCategoriesOf(l.categories, l.entries, made, today: l.today),
  );
}

void main() {
  // Review 62, #1 (HIGH): months left counts the payment day of this month as
  // still to come once it is paid, and when paying a few days early.
  // 120,000 at 0% over 12 months, 本金平均攤還: 10,000 a month, first paid
  // on 1/5.
  group('R62 #1 months left', () {
    LoanPeriod? at(int owed, DateTime today) => LoanProgress(
      owed: owed,
      rate: 0,
      months: 12,
      repay: LoanRepay.principal,
      start: DateTime.utc(2026, 1, 5),
      today: today,
    ).thisPeriod;
    test('on the due day, before paying the 2nd: 10,000 (holds)', () {
      expect(at(110000, DateTime.utc(2026, 2, 5))!.principal, 10000);
    });
    test('paying the 2nd three days early: should be 10,000', () {
      expect(at(110000, DateTime.utc(2026, 2, 2))!.principal, 10000);
    });
    test('after paying the 1st, 每月約 for the rest of January: 10,000', () {
      expect(
        LoanProgress(
          owed: 110000,
          rate: 0,
          months: 12,
          repay: LoanRepay.principal,
          start: DateTime.utc(2026, 1, 5),
          today: DateTime.utc(2026, 1, 20),
        ).plan!.first,
        10000,
      );
    });
  });

  // Review 62, #2 (MEDIUM): an edited payback loses the sums it was ticked
  // against, because they are paid off and no longer in owedSums.
  test('R62 #2 editing a ticked payback keeps its settles', () {
    final l = Ledger(
      today: DateTime.utc(2026, 10, 20),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 0),
      ],
      categories: const [],
      entries: [paidFor('lunch', 1, 300), paidFor('taxi', 2, 200)],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(l, type: EntryType.income)
      ..lend(back: true)
      ..to = 'ann'
      ..payAll();
    form.togglePaying('lunch');
    final saved = form.buildAll().single;
    l.entryCommands.add(saved);
    List<(String, int)> owed() => [
      for (final (e, left) in l.reportService.owedBy('ann')) (e.id, left),
    ];
    expect(owed(), [('lunch', 300)]);
    // Open it again and change only the note.
    final again = ComposeForm(
      l,
      type: EntryType.transfer,
      editing: l.entries.byId(saved.id),
    )..note = '還計程車';
    saveForm(l, again);
    expect(l.entries.byId(saved.id)!.settles, ['taxi']);
    expect(owed(), [('lunch', 300)]);
  });

  // Review 62, #3 (MEDIUM): a book that already keeps bank interest under an
  // income category 利息 gets the loan interest as spending under it.
  test('R62 #3 an income category named 利息', () async {
    final l = loanBook(
      cats: [
        ...starterCategories(),
        Category('利息', 'coins', 0xFF000000, income: true),
      ],
    );
    final form = ComposeForm(
      l,
      type: EntryType.transfer,
      draft: l.transferDrafts.repay('house', principal: 2500, interest: 2500),
    );
    saveForm(l, form);
    final r = l.reportService;
    expect(
      r.spendingBetween(DateTime.utc(2026, 10, 1), DateTime.utc(2026, 10, 31)),
      {'貸款利息': 2500},
    );
    expect(l.categories.byName('利息').income, isTrue);
    expect(l.categories.byName('貸款利息').income, isFalse);
    final spendCats = l.categories.forEntries(income: false).map((c) => c.name);
    expect(spendCats, contains('貸款利息'));
  });

  test('R62 #3b parity and shapes with the income 利息', () async {
    final l = loanBook(
      cats: [
        ...starterCategories(),
        Category('利息', 'coins', 0xFF000000, income: true),
      ],
    );
    l.entryCommands.add(
      l.transferDrafts
          .repay('house', principal: 2500, interest: 2500)
          .withId('pay'),
    );
    final b = await post(l);
    final parity = await checkParity(today: figuresOf(l), reader: b.reader);
    expect(parity.shapes, isEmpty);
  });

  // Review 62, #4 (LOW-MEDIUM): 利息 renamed; the next repayment brings a second
  // 利息 back.
  test('R62 #4 a renamed 利息 is not found again', () {
    final l = loanBook();
    saveForm(
      l,
      ComposeForm(
        l,
        type: EntryType.transfer,
        draft: l.transferDrafts.repay('house', principal: 1, interest: 1),
      ),
    );
    final c = l.categories.byName('利息');
    l.categoryCommands.updateCategory(
      '利息',
      Category('房貸利息', c.icon, c.color, id: c.id),
    );
    saveForm(
      l,
      ComposeForm(
        l,
        type: EntryType.transfer,
        draft: l.transferDrafts.repay('house', principal: 1, interest: 1),
      ),
    );
    final names = [for (final c in l.categories.all) c.name];
    expect(names.where((n) => n.contains('利息')), ['房貸利息']);
    expect(l.entries.all.last.feeAs, '房貸利息');
  });

  // Review 62, #5 (LOW): an old payment into the loan with a bank 手續費, opened
  // and saved again for its note, moves the fee to 利息.
  test('R62 #5 re-saving an old fee into a loan', () {
    final old = Entry(
      id: 'old',
      date: DateTime.utc(2026, 9, 4),
      type: EntryType.transfer,
      amount: 10000,
      account: 'bank',
      to: 'house',
      fee: 15,
      category: transferCategory,
    );
    final l = loanBook(entries: [old]);
    final f = ComposeForm(l, type: EntryType.transfer, editing: old)
      ..note = 'x';
    saveForm(l, f);
    expect(l.entries.byId('old')!.feeAs, isNull);
  });

  // Review 62, #6 (MEDIUM): 期初欠款 unticked, the lunch ticked; owedBy still pays
  // what was owed from the start first, so the lunch stays owed.
  test('R62 #6 an unticked 期初欠款 is paid first anyway', () {
    final l = Ledger(
      today: DateTime.utc(2026, 10, 20),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 500),
      ],
      categories: const [],
      entries: [paidFor('lunch', 1, 300)],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    List<(String, int)> owed() => [
      for (final (e, left) in l.reportService.owedBy('ann')) (e.id, left),
    ];
    expect(owed(), [('lunch', 300), ('opening:ann', 500)]);
    final form = ComposeForm(l, type: EntryType.income)
      ..lend(back: true)
      ..to = 'ann'
      ..payAll();
    form.togglePaying('opening:ann');
    expect(form.amount, 300);
    final saved = form.buildAll().single;
    expect(saved.settles, ['lunch']);
    l.entryCommands.add(saved);
    expect(owed(), [('opening:ann', 500)]);
  });

  test('R62 #6b payAll keeps the made-up id of 期初欠款 in settles', () {
    final l = Ledger(
      today: DateTime.utc(2026, 10, 20),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 500),
      ],
      categories: const [],
      entries: [paidFor('lunch', 1, 300)],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(l, type: EntryType.income)
      ..lend(back: true)
      ..to = 'ann'
      ..payAll();
    final settles = form.buildAll().single.settles;
    expect(settles, isNot(contains('opening:ann')));
    expect(settles, contains(TransferDrafts.openingSettled));
    // Ticked, what was owed from the start is paid by it as any sum.
    l.entryCommands.add(form.buildAll().single);
    expect(l.reportService.owedBy('ann'), isEmpty);
  });
}
