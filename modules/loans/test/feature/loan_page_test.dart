import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_loans/calc/loan_plan.dart';
import 'package:ledger_loans/feature/loan_page.dart';
import 'package:shell/book.dart';

import '../support/fake_book.dart';

void main() {
  final paid = transfer(
    'pay',
    DateTime.utc(2026, 9, 10),
    10000,
    from: 'bank',
    to: 'car',
  );

  FakeBook book() => FakeBook(
    accounts: const [
      BookAccount(
        id: 'car',
        name: '車貸',
        kind: AccountKind.loan,
        currency: 'TWD',
        principal: 120000,
        rate: 0,
        months: 12,
        repay: 'even',
      ),
      BookAccount(
        id: 'bank',
        name: '銀行',
        kind: AccountKind.bank,
        currency: 'TWD',
      ),
    ],
    balances: {'car': -90000},
    entries: {
      'car': [paid],
    },
  );

  testWidgets('what is left, borrowed and paid, the month\'s payment, and '
      'each payment with where it came from', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(LoanPage(page: b.page(), debts: b, loanId: 'car')),
    );
    expect(find.text('90,000'), findsWidgets);
    expect(find.text('原借 120,000'), findsOneWidget);
    // 120,000 - 90,000 = 30,000 paid.
    expect(find.text('已還 30,000'), findsOneWidget);
    // 120,000 at no interest over 12 months: 10,000 a month.
    expect(find.text('本息平均 · 每月約 10,000'), findsOneWidget);
    expect(find.text('還款 9/10'), findsOneWidget);
    expect(find.text('從 銀行'), findsOneWidget);
    await tester.tap(find.text('記一筆還款'));
    await tester.tap(find.text('還款 9/10'));
    expect(b.asked, ['compose transfer bank>car', 'show pay']);
  });

  testWidgets('編輯 and 對帳 from its ⋯', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(LoanPage(page: b.page(), debts: b, loanId: 'car')),
    );
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('對帳'));
    await tester.pumpAndSettle();
    expect(b.asked, ['editLoan car', 'reconcile car']);
    expect(find.byType(LoanPage), findsOneWidget);
  });

  test('how a loan is paid back, by the name kept', () {
    expect(repayOf('principal'), LoanRepay.principal);
    expect(repayOf(null), LoanRepay.even);
    expect(repayOf('?'), LoanRepay.even);
  });

  testWidgets('money taken out is named by its entry; a loan deleted in its '
      'form closes the page', (tester) async {
    final taken = transfer(
      'out',
      DateTime.utc(2026, 1, 5),
      120000,
      from: 'car',
      to: 'bank',
      note: '撥款',
    );
    final b = FakeBook(
      accounts:
          book().openAccounts(AccountKind.loan) +
          book().openAccounts(AccountKind.bank),
      balances: {'car': -90000},
      entries: {
        'car': [taken],
      },
      gone: true,
    );
    await tester.pumpWidget(
      onPhone(LoanPage(page: b.page(), debts: b, loanId: 'car')),
    );
    expect(find.textContaining('撥款'), findsOneWidget);
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    expect(b.asked, ['editLoan car', 'back']);
  });

  testWidgets('on a narrow phone with large text the words go under the '
      'ring; a loan gone closes the page', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final b = book();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: onPhone(LoanPage(page: b.page(), debts: b, loanId: 'car')),
      ),
    );
    expect(find.text('尚欠'), findsOneWidget);
    await tester.pumpWidget(
      onPhone(LoanPage(page: b.page(), debts: b, loanId: 'gone')),
    );
    await tester.pump();
    expect(b.asked, ['back']);
  });

  testWidgets('with its first payment known, the month\'s payment is on what '
      'is still owed over the months left (review 53, 2)', (tester) async {
    final b = FakeBook(
      accounts: const [
        BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
          principal: 1200000,
          rate: 250,
          months: 120,
          repay: 'principal',
        ),
      ],
      balances: {'car': -600000},
    );
    final started = FakeBook(
      accounts: [
        BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
          principal: 1200000,
          rate: 250,
          months: 120,
          repay: 'principal',
          // Today is 4 October 2026: 60 months gone, 60 left.
          start: DateTime.utc(2021, 10, 4),
        ),
      ],
      balances: {'car': -600000},
    );
    await tester.pumpWidget(
      onPhone(LoanPage(page: b.page(), debts: b, loanId: 'car')),
    );
    // Without a start, the loan as taken out: 10,000 + 2,500 in month 1.
    expect(find.text('本金平均 · 本月 12,500'), findsOneWidget);
    await tester.pumpWidget(
      onPhone(LoanPage(page: started.page(), debts: started, loanId: 'car')),
    );
    // 600,000 / 60 = 10,000, + 600,000 * 2.5% / 12 = 1,250.
    expect(find.text('本金平均 · 本月 11,250'), findsOneWidget);
  });

  testWidgets('D131: 記一筆還款 opens on the month\'s principal, with its '
      'interest as spending under 利息 (probe P3)', (tester) async {
    final b = FakeBook(
      accounts: const [
        BookAccount(
          id: 'house',
          name: '房貸',
          kind: AccountKind.loan,
          currency: 'TWD',
          principal: 1200000,
          rate: 250,
          months: 120,
          repay: 'even',
        ),
      ],
      balances: {'house': -1200000},
    );
    await tester.pumpWidget(
      onPhone(LoanPage(page: b.page(), debts: b, loanId: 'house')),
    );
    await tester.tap(find.text('記一筆還款'));
    // Month 1 of 11,312: 1,200,000 * 2.5% / 12 = 2,500 interest, the rest
    // 8,812 principal.
    final draft = b.drafted!;
    expect((draft.amount, draft.fee, draft.feeAs), (8812, 2500, '利息'));
    expect((draft.account, draft.to), ('bank', 'house'));
    expect(draft.amount + draft.fee, 11312);
  });

  testWidgets('D143: after a lump sum, 每月約 says it is on a shortened '
      'term', (tester) async {
    FakeBook paidIn(List<({DateTime day, int amount})> paid, int owed) =>
        FakeBook(
          accounts: [
            BookAccount(
              id: 'car',
              name: '車貸',
              kind: AccountKind.loan,
              currency: 'TWD',
              principal: 120000,
              rate: 0,
              months: 12,
              repay: 'even',
              start: DateTime.utc(2026, 9, 4),
              paid: paid,
            ),
          ],
          balances: {'car': -owed},
        );
    final lump = paidIn([
      (day: DateTime.utc(2026, 9, 4), amount: 10000),
      (day: DateTime.utc(2026, 9, 20), amount: 50000),
    ], 60000);
    await tester.pumpWidget(
      onPhone(LoanPage(page: lump.page(), debts: lump, loanId: 'car')),
    );
    // 60,000 over the 6 months left once 6 are paid: 10,000.
    expect(find.text('本息平均 · 每月約 10,000（依縮短年限計）'), findsOneWidget);
    final regular = paidIn([
      (day: DateTime.utc(2026, 9, 4), amount: 10000),
    ], 110000);
    await tester.pumpWidget(
      onPhone(LoanPage(page: regular.page(), debts: regular, loanId: 'car')),
    );
    expect(find.text('本息平均 · 每月約 10,000'), findsOneWidget);
  });

  testWidgets('review 76, 5: a last payment a little short leaves a last '
      'period to pay, not an empty draft', (tester) async {
    final b = FakeBook(
      accounts: [
        BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
          principal: 120000,
          rate: 0,
          months: 12,
          repay: 'even',
          start: DateTime.utc(2025, 10, 1),
          paid: [
            for (var i = 0; i < 11; i++)
              (day: DateTime.utc(2025, 10 + i, 1), amount: 10000),
            (day: DateTime.utc(2026, 9, 1), amount: 9000),
          ],
        ),
      ],
      balances: {'car': -1000},
    );
    await tester.pumpWidget(
      onPhone(LoanPage(page: b.page(), debts: b, loanId: 'car')),
    );
    expect(find.text('本息平均 · 每月約 1,000'), findsOneWidget);
    await tester.tap(find.text('記一筆還款'));
    expect((b.drafted!.amount, b.drafted!.fee), (1000, 0));
  });
}
