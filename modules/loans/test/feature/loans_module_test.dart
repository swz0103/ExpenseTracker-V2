import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:kernel/kernel.dart';
import 'package:ledger_loans/src/feature/loans_module.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_loans/src/feature/debts_page.dart';
import 'package:ledger_loans/src/model/debts_reads.dart';
import 'package:shell/points.dart';

import '../support/fake_book.dart';

DebtsReads _reads(BookView book) => book as FakeBook;

const twd = CurrencyCode('TWD');
const accounts = OwnerId('accounts');
const bank = AccountId('acct:bank');
const car = AccountId('acct:car');
const amy = AccountId('acct:amy');
const opening = AccountId('equity:opening');

LedgerAccount money(AccountId id, AccountClass cls, String tag) =>
    LedgerAccount(
      id: id,
      cls: cls,
      name: id.value,
      owner: accounts,
      currency: twd,
      tag: tag,
    );

void main() {
  test('the module claims the loans and the people for the balance sheet; '
      'the journal values them, and the rows add up to net worth', () {
    final day = Day.of(BusinessDate(2026, 3, 1));
    final store = MemoryPostingStore();
    final tree = AccountTree([
      money(bank, AccountClass.asset, 'bank'),
      money(car, AccountClass.liability, 'loan'),
      money(amy, AccountClass.asset, 'receivable'),
      const LedgerAccount(
        id: opening,
        cls: AccountClass.equity,
        name: 'opening',
        owner: accounts,
      ),
    ]);
    var line = 0;
    Posting p(AccountId account, int amount) => Posting(
      intent: const IntentId('open'),
      line: line++,
      account: account,
      amount: amount,
      currency: twd,
      date: day,
      seq: 1,
    );
    store.put(
      IntentRow(
        id: const IntentId('open'),
        type: const IntentType('o'),
        date: day,
        seq: 1,
      ),
      // The bank holds 50,000, 300,000 is owed on the car, Amy owes 1,200.
      [p(bank, 50000), p(car, -300000), p(amy, 1200), p(opening, 248800)],
    );
    final contributions = Contributions();
    LoansModule.install(contributions, const ModuleHost(), debts: _reads);
    final sheet = BookReader(store, tree, contributions, twd).balanceSheet(day);
    expect(
      [for (final r in sheet.rows) (r.owner, r.row, r.worth)],
      [
        (LoansModule.owner, 'loans.loans', -300000),
        (LoansModule.owner, 'loans.people', 1200),
      ],
    );
    expect(sheet.unclaimed.accounts, [bank]);
    // 50000 - 300000 + 1200 = -248800.
    expect(
      sheet.unclaimed.worth + sheet.rows[0].worth + sheet.rows[1].worth,
      -248800,
    );
    expect(sheet.net, -248800);
    expect(sheet.contested, isEmpty);
  });

  test('installed twice into one registry, it is refused; into two, each '
      'holds it once', () {
    final one = Contributions();
    LoansModule.install(one, const ModuleHost(), debts: _reads);
    expect(
      () => LoansModule.install(one, const ModuleHost(), debts: _reads),
      throwsA(isA<DuplicateContribution>()),
    );
    final other = Contributions();
    LoansModule.install(other, const ModuleHost(), debts: _reads);
    expect(other.of(sheetClaims), hasLength(2));
    expect(
      [for (final p in other.of(ShellPoints.pages)) p.key],
      [LoansPages.debts, LoansPages.account],
    );
    expect(other.of(ShellPoints.pages).last.parent, LoansPages.debts);
    expect(
      {for (final a in other.of(ShellPoints.accountPages)) a.kind: a.page},
      {
        AccountKind.loan: LoansPages.account,
        AccountKind.receivable: LoansPages.account,
      },
    );
    final more = other.of(ShellPoints.moreEntries).single;
    expect(
      (more.key, more.group, more.order),
      ('loans', MoreGroup.plans, MoreOrder.loans),
    );
  });

  test('the module owns the loans and the people, by their tag', () {
    expect(
      LoansModule.owns(money(car, AccountClass.liability, 'loan')),
      isTrue,
    );
    expect(
      LoansModule.owns(money(amy, AccountClass.asset, 'receivable')),
      isTrue,
    );
    expect(LoansModule.owns(money(bank, AccountClass.asset, 'bank')), isFalse);
  });

  testWidgets('its button on 更多 says what people owe and opens its page', (
    tester,
  ) async {
    final c = Contributions();
    LoansModule.install(c, const ModuleHost(), debts: _reads);
    final book = FakeBook(
      accounts: const [
        BookAccount(
          id: 'amy',
          name: 'Amy',
          kind: AccountKind.receivable,
          currency: 'TWD',
        ),
      ],
      balances: {'amy': 1200},
    );
    final opened = <PageKey>[];
    final more = c.of(ShellPoints.moreEntries).single;
    await tester.pumpWidget(
      onPhone(
        Builder(
          builder: (context) =>
              more.build(context, MoreContext(book: book, open: opened.add)),
        ),
      ),
    );
    expect(find.text('欠你 1,200'), findsOneWidget);
    await tester.tap(find.text('代墊與借貸'));
    expect(opened, [LoansPages.debts]);
  });

  testWidgets('the account page is a person\'s or a loan\'s, and closes '
      'for one gone', (tester) async {
    final book = FakeBook(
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
        ),
      ],
    );
    for (final (id, name) in [('amy', 'Amy'), ('car', '車貸')]) {
      await tester.pumpWidget(
        onPhone(LoansModule.accountPage(book.page(id: id), book)),
      );
      expect(find.text(name), findsWidgets);
    }
    await tester.pumpWidget(
      onPhone(LoansModule.accountPage(book.page(id: 'gone'), book)),
    );
    await tester.pump();
    expect(book.asked, contains('back'));
  });

  testWidgets('its pages, as the app builds them from the point', (
    tester,
  ) async {
    final c = Contributions();
    LoansModule.install(c, const ModuleHost(), debts: _reads);
    final book = FakeBook(
      accounts: const [
        BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
        ),
      ],
    );
    for (final (page, id) in [
      (LoansPages.debts, null),
      (LoansPages.account, 'car'),
    ]) {
      final shellPage = c
          .of(ShellPoints.pages)
          .singleWhere((p) => p.key == page);
      await tester.pumpWidget(
        onPhone(
          Builder(
            builder: (context) => shellPage.build(context, book.page(id: id)),
          ),
        ),
      );
      expect(find.text('車貸'), findsWidgets);
    }
  });
}
