import 'dart:math' show pow;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_loans/src/feature/loan_page.dart';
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
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('尚欠'), findsOneWidget);
    expect(find.text('90,000'), findsOneWidget);
    expect(find.text('原借'), findsOneWidget);
    expect(find.text('120,000'), findsOneWidget);
    // 120,000 - 90,000 = 30,000 paid, a quarter.
    expect(find.text('已還'), findsOneWidget);
    expect(find.text('30,000'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect((bar.value, bar.semanticsValue), (0.25, '25%'));
    // 120,000 at no interest over 12 months: 10,000 a month.
    expect(find.text('本息平均 · 每月約 10,000'), findsOneWidget);
    expect(find.text('還款 9/10'), findsOneWidget);
    expect(find.text('從 銀行'), findsOneWidget);
    await tester.tap(find.text('記一筆還款'));
    await tester.tap(find.text('還款 9/10'));
    expect(b.asked, ['compose transfer bank>car', 'show pay']);
  });

  testWidgets('a payment from a US\$ account shows what the loan received', (
    tester,
  ) async {
    // US$330.00 (33,000 cents) out of the account, NT$10,000 into the loan.
    final fromUsd = TransferDrafts.between(
      id: 'usd',
      date: DateTime.utc(2026, 9, 12),
      from: 'usd',
      to: 'car',
      amount: 33000,
      received: 10000,
    );
    final b = FakeBook(
      accounts: [
        ...book().openAccounts(AccountKind.loan),
        const BookAccount(
          id: 'usd',
          name: '美元',
          kind: AccountKind.bank,
          currency: 'USD',
        ),
      ],
      balances: {'car': -80000},
      entries: {
        'car': [fromUsd],
      },
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('從 美元'), findsOneWidget);
    expect(find.text('10,000'), findsOneWidget);
    expect(find.text('33,000'), findsNothing);
  });

  testWidgets('編輯 at the top and 對帳 beside 記一筆還款', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    await tester.tap(find.text('編輯'));
    await tester.tap(find.text('對帳'));
    await tester.pumpAndSettle();
    expect(b.asked, ['editLoan car', 'reconcile car']);
    expect(find.byType(LoanPage), findsOneWidget);
  });

  testWidgets('its figures are read in words, and hidden ones as hidden', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final b = book();
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    // The head in one breath.
    expect(
      find.bySemanticsLabel('尚欠\n90,000 元\n本息平均 · 每月約 10,000 元'),
      findsOneWidget,
    );
    b.hidden = true;
    await tester.pumpWidget(
      onPhone(
        LoanPage(
          key: UniqueKey(),
          page: b.page(),
          debts: b,
          looks: b.looks,
          loanId: 'car',
        ),
      ),
    );
    expect(find.textContaining(RegExp(r'\d,\d{3}')), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'\d,\d{3}')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('金額已隱藏')), findsWidgets);
    semantics.dispose();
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
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.textContaining('撥款'), findsOneWidget);
    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    expect(b.asked, ['editLoan car', 'back']);
  });

  testWidgets('on a narrow phone with large text an amount goes under its '
      'words; a loan gone closes the page', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final b = book();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: onPhone(
          LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
        ),
      ),
    );
    final what = tester.getRect(find.text('還款 9/10'));
    final amount = tester.getRect(find.text('10,000'));
    expect(amount.top, greaterThanOrEqualTo(what.bottom));
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'gone'),
      ),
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
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    // Without a start, the loan as taken out pays down 10,000 a month,
    // with this month's interest on what is owed now (1,250), as the
    // 記一筆還款 draft asks; not month 1's 2,500 on all 1,200,000.
    expect(find.text('本金平均 · 本月 11,250'), findsOneWidget);
    await tester.pumpWidget(
      onPhone(
        LoanPage(
          page: started.page(),
          debts: started,
          looks: started.looks,
          loanId: 'car',
        ),
      ),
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
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'house'),
      ),
    );
    await tester.tap(find.text('記一筆還款'));
    // Month 1 of 11,312: 1,200,000 * 2.5% / 12 = 2,500 interest, the rest
    // 8,812 principal.
    final draft = b.drafted!;
    expect((draft.amount, draft.fee, draft.feeAs), (8812, 2500, '利息'));
    expect((draft.account, draft.to), ('bank', 'house'));
    expect(draft.amount + draft.fee, 11312);
  });

  group('a loan partly paid back, with no count of its own', () {
    // 400,000 borrowed at 2.5% over 60 months, 286,000 still owed, no
    // first payment day and no periods paid given.
    FakeBook partly(String repay) => FakeBook(
      accounts: [
        BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
          principal: 400000,
          rate: 250,
          months: 60,
          repay: repay,
        ),
      ],
      balances: {'car': -286000},
    );

    // Worked out apart from the app, in floating point.
    const r = 0.025 / 12;
    final level = (400000 * r / (1 - pow(1 + r, -60))).round();
    final interest = (286000 * r).round();

    testWidgets('本息平均: 每月約 and the 記一筆還款 draft are the same '
        'payment, and no period is proposed', (tester) async {
      expect((level, interest), (7099, 596));
      final b = partly('even');
      await tester.pumpWidget(
        onPhone(
          LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
        ),
      );
      expect(find.text('本息平均 · 每月約 7,099'), findsOneWidget);
      expect(find.text('填入目前已繳期數，計算會更準'), findsOneWidget);
      await tester.tap(find.text('記一筆還款'));
      final draft = b.drafted!;
      // The bank's payment, its interest on what is owed now: not 286,000
      // spread over 60 months again (5,076, as 第 1 期).
      expect((draft.amount, draft.fee), (level - interest, interest));
      expect(draft.amount + draft.fee, 7099);
      expect(draft.loanPeriod, isNull);
    });

    testWidgets('本金平均: 本月 is what the draft asks', (tester) async {
      final b = partly('principal');
      await tester.pumpWidget(
        onPhone(
          LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
        ),
      );
      // 400,000 / 60 = 6,666 a month, with a month's interest on 286,000.
      final payment = 400000 ~/ 60 + interest;
      expect(payment, 7262);
      expect(find.text('本金平均 · 本月 7,262'), findsOneWidget);
      await tester.tap(find.text('記一筆還款'));
      final draft = b.drafted!;
      expect((draft.amount, draft.fee), (6666, interest));
      expect(draft.loanPeriod, isNull);
    });
  });

  FakeBook car({
    List<({DateTime day, int amount})> paid = const [],
    int owed = 120000,
    int? paidPeriods,
    List<({DateTime day, int period})> marks = const [],
    List<({DateTime day, int amount, bool whole})> unmarked = const [],
    ({String kind, DateTime on, int? keep})? prepay,
    int months = 12,
  }) => FakeBook(
    accounts: [
      BookAccount(
        id: 'car',
        name: '車貸',
        kind: AccountKind.loan,
        currency: 'TWD',
        principal: 120000,
        rate: 0,
        months: months,
        repay: 'even',
        start: DateTime.utc(2026, 9, 4),
        paid: paid,
        paidPeriods: paidPeriods,
        paidAsOf: paidPeriods == null ? null : DateTime.utc(2026, 9, 10),
        marks: marks,
        unmarked: unmarked,
        prepay: prepay,
      ),
    ],
    balances: {'car': -owed},
  );

  testWidgets('D144: a loan with no count of its own asks for one, and '
      'the ask opens the form', (tester) async {
    final b = car(
      paid: [(day: DateTime.utc(2026, 9, 4), amount: 10000)],
      owed: 110000,
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('本息平均 · 每月約 10,000'), findsOneWidget);
    await tester.tap(find.text('填入目前已繳期數，計算會更準'));
    expect(b.asked, contains('editLoan car'));
  });

  testWidgets('D144: with a count, the page says it, asks nothing, and '
      'the draft pays the next period', (tester) async {
    final b = car(
      owed: 60000,
      paidPeriods: 5,
      marks: [(day: DateTime.utc(2026, 9, 20), period: 6)],
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('填入目前已繳期數，計算會更準'), findsNothing);
    expect(find.text('已繳 6／12 期'), findsOneWidget);
    expect(find.text('本息平均 · 每月約 10,000'), findsOneWidget);
    await tester.tap(find.text('記一筆還款'));
    expect((b.drafted!.amount, b.drafted!.loanPeriod), (10000, 7));
  });

  testWidgets('R103-5: a period paid ahead and a prepayment beside it are '
      'both said', (tester) async {
    final day = DateTime.utc(2026, 9, 20);
    final b = car(
      owed: 41000,
      paidPeriods: 5,
      paid: [(day: day, amount: 10000), (day: day, amount: 19000)],
      marks: [(day: day, period: 6)],
      unmarked: [(day: day, amount: 19000, whole: false)],
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('已繳 6／12 期'), findsOneWidget);
    expect(find.text('預繳 1 期，其餘 9,000 提前還本金（降低月付金）'), findsOneWidget);
    // 41,000 and the 10,000 held, over the 6 months left.
    expect(find.text('本息平均 · 每月約 8,500'), findsOneWidget);
  });

  testWidgets('D151: a period paid ahead is held, and the page says so', (
    tester,
  ) async {
    final day = DateTime.utc(2026, 9, 20);
    final b = car(
      owed: 50000,
      paidPeriods: 5,
      paid: [(day: day, amount: 10000), (day: day, amount: 10000)],
      marks: [(day: day, period: 6)],
      unmarked: [(day: day, amount: 10000, whole: false)],
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('已繳 6／12 期'), findsOneWidget);
    expect(find.text('預繳 1 期'), findsOneWidget);
    expect(find.text('本息平均 · 每月約 10,000'), findsOneWidget);
  });

  testWidgets('a loan with no terms drafts a payment to fill in', (
    tester,
  ) async {
    final b = FakeBook(
      accounts: [
        const BookAccount(
          id: 'car',
          name: '車貸',
          kind: AccountKind.loan,
          currency: 'TWD',
        ),
      ],
      balances: {'car': -1000},
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('填入目前已繳期數，計算會更準'), findsNothing);
    await tester.tap(find.text('記一筆還款'));
    expect((b.drafted!.amount, b.drafted!.loanPeriod), (0, null));
  });

  testWidgets('D145: 每月約 follows the prepayment chosen and says which', (
    tester,
  ) async {
    final shorter = car(
      owed: 50000,
      paidPeriods: 2,
      months: 7,
      prepay: (kind: 'shorten', on: DateTime.utc(2026, 9, 20), keep: 10000),
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(
          page: shorter.page(),
          debts: shorter,
          looks: shorter.looks,
          loanId: 'car',
        ),
      ),
    );
    expect(find.text('本息平均 · 每月約 10,000（縮短年限）'), findsOneWidget);
    final lower = car(
      owed: 50000,
      paidPeriods: 2,
      prepay: (kind: 'lower', on: DateTime.utc(2026, 9, 20), keep: null),
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(
          page: lower.page(),
          debts: lower,
          looks: lower.looks,
          loanId: 'car',
        ),
      ),
    );
    expect(find.text('本息平均 · 每月約 5,000（降低月付金）'), findsOneWidget);
    // A way a later version knows reads as none.
    final later = car(
      owed: 50000,
      paidPeriods: 2,
      prepay: (kind: 'later', on: DateTime.utc(2026, 9, 20), keep: null),
    );
    await tester.pumpWidget(
      onPhone(
        LoanPage(
          page: later.page(),
          debts: later,
          looks: later.looks,
          loanId: 'car',
        ),
      ),
    );
    expect(find.text('本息平均 · 每月約 5,000'), findsOneWidget);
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
      onPhone(
        LoanPage(page: b.page(), debts: b, looks: b.looks, loanId: 'car'),
      ),
    );
    expect(find.text('本息平均 · 每月約 1,000'), findsOneWidget);
    await tester.tap(find.text('記一筆還款'));
    expect((b.drafted!.amount, b.drafted!.fee), (1000, 0));
  });
}
