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
}
