import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show AccountKind, TransferDrafts;
import 'package:ledger_loans/src/feature/debts_page.dart';
import 'package:ledger_loans/src/feature/person_page.dart';
import 'package:shell/book.dart';

import '../support/fake_book.dart';

void main() {
  FakeBook book() => FakeBook(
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
        principal: 400000,
      ),
    ],
    balances: {'amy': 1200, 'car': -300000},
  );

  testWidgets('both ways on top, a square for each person, a card for each '
      'loan, each opening its page', (tester) async {
    final b = book();
    await tester.pumpWidget(onPhone(DebtsPage(page: b.page(), debts: b)));
    expect(find.text('別人欠你'), findsOneWidget);
    expect(find.text('1,200'), findsWidgets);
    expect(find.text('300,000'), findsWidgets);
    // Owed from the start, with no sum of its own: still owed, never
    // 沒有欠款 beside 欠你 1,200.
    expect(find.bySemanticsLabel(RegExp('^Amy，欠你 1,200，還沒收回')), findsOneWidget);
    expect(find.textContaining('沒有欠款'), findsNothing);
    await tester.tap(find.text('Amy'));
    await tester.tap(find.text('車貸'));
    expect(b.asked, ['open loans.account amy', 'open loans.account car']);
  });

  testWidgets('新增貸款 opens the loan form; back returns', (tester) async {
    final b = book();
    await tester.pumpWidget(onPhone(DebtsPage(page: b.page(), debts: b)));
    await tester.tap(find.byTooltip('新增貸款'));
    expect(b.asked, ['addLoan']);
  });

  testWidgets('nobody and no loan yet: how they come on it', (tester) async {
    final b = FakeBook(accounts: const []);
    await tester.pumpWidget(onPhone(DebtsPage(page: b.page(), debts: b)));
    expect(find.textContaining('記一筆支出時按「代墊」選人'), findsOneWidget);
    expect(find.textContaining('房貸、信貸或車貸'), findsOneWidget);
  });

  testWidgets('hidden amounts are dots', (tester) async {
    final b = book()..hidden = true;
    await tester.pumpWidget(onPhone(DebtsPage(page: b.page(), debts: b)));
    expect(find.text('1,200'), findsNothing);
    expect(find.text('••••'), findsWidgets);
  });

  test('the first letter of a name, a mark, and the board of rows', () {
    expect(const PersonInitial('Amy').name, 'Amy');
    expect(
      debtBoardRuns('還款紀錄', 0, (_) => throw StateError('none')),
      hasLength(2),
    );
    expect(LoansPages.debts.value, 'loans.debts');
  });

  testWidgets('a person owing for some days says the oldest', (tester) async {
    final lunch = transfer(
      'lunch',
      DateTime.utc(2026, 10, 1),
      1200,
      from: 'bank',
      to: 'amy',
    );
    final b = FakeBook(
      accounts: book().openAccounts(AccountKind.receivable),
      balances: {'amy': 1200},
      owed: {
        'amy': [(lunch, 1200)],
      },
    );
    await tester.pumpWidget(onPhone(DebtsPage(page: b.page(), debts: b)));
    // 4 October - 1 October = 3 days.
    expect(find.text('最久 3 天'), findsOneWidget);
  });

  testWidgets('UX-06: a sum lent today says 今天借出, not 最久 0 天', (tester) async {
    final lunch = transfer(
      'lunch',
      DateTime.utc(2026, 10, 4),
      1200,
      from: 'bank',
      to: 'amy',
    );
    final b = FakeBook(
      accounts: book().openAccounts(AccountKind.receivable),
      balances: {'amy': 1200},
      owed: {
        'amy': [(lunch, 1200)],
      },
    );
    await tester.pumpWidget(onPhone(DebtsPage(page: b.page(), debts: b)));
    expect(find.text('今天借出'), findsOneWidget);
    expect(find.textContaining('0 天'), findsNothing);
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
    );
    expect(find.text('1 筆還沒收回 · 今天借出'), findsOneWidget);
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('0 天'), findsNothing);
  });

  // R136-2: what a person owed from the start has no known day: its row
  // is dated today or the first dealing for its order only, and a
  // person months old said 今天借出.
  for (final dated in [DateTime.utc(2026, 10, 4), DateTime.utc(2026, 9, 1)]) {
    testWidgets('R136-2: owed from the start (row dated ${dated.month}/'
        '${dated.day}) says 期初就欠, with no day or age', (tester) async {
      final opening = TransferDrafts.openingOwed(
        'amy',
        date: dated,
        amount: 500,
      );
      final b = FakeBook(
        accounts: book().openAccounts(AccountKind.receivable),
        balances: {'amy': 500},
        owed: {
          'amy': [(opening, 500)],
        },
      );
      await tester.pumpWidget(onPhone(DebtsPage(page: b.page(), debts: b)));
      expect(find.text('期初就欠'), findsOneWidget);
      expect(find.textContaining('今天'), findsNothing);
      expect(find.textContaining('最久'), findsNothing);
      await tester.pumpWidget(
        onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
      );
      expect(find.text('1 筆還沒收回 · 期初就欠'), findsOneWidget);
      // Its row: what it is, no day and no days waited.
      expect(find.text('期初欠款'), findsOneWidget);
      expect(find.textContaining('今天'), findsNothing);
      expect(find.textContaining(RegExp(r'\d+/\d+')), findsNothing);
      expect(find.textContaining(RegExp(r'\d 天')), findsNothing);
    });
  }

  testWidgets('R136-2: a sum lent later, with one owed from the start, '
      'says each as it is', (tester) async {
    final lunch = transfer(
      'lunch',
      DateTime.utc(2026, 10, 1),
      1200,
      from: 'bank',
      to: 'amy',
    );
    final opening = TransferDrafts.openingOwed(
      'amy',
      date: DateTime.utc(2026, 10, 1),
      amount: 500,
    );
    final b = FakeBook(
      accounts: book().openAccounts(AccountKind.receivable),
      balances: {'amy': 1700},
      owed: {
        'amy': [(lunch, 1200), (opening, 500)],
      },
    );
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
    );
    expect(find.text('2 筆還沒收回 · 期初就欠'), findsOneWidget);
    expect(find.text('3 天'), findsOneWidget);
  });
}
