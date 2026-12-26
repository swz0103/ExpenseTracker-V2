import 'package:design/design_system.dart';
import 'package:flutter/material.dart';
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

  testWidgets('both ways on top, a row for each person, a card for each '
      'loan, each opening its page', (tester) async {
    final semantics = tester.ensureSemantics();
    final b = book();
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.text('別人欠你'), findsOneWidget);
    expect(find.text('1,200'), findsOneWidget);
    expect(find.text('1 人'), findsOneWidget);
    expect(find.text('你還欠'), findsOneWidget);
    expect(find.text('300,000'), findsOneWidget);
    expect(find.text('1 筆貸款'), findsOneWidget);
    expect(find.text('代墊 · 1 人'), findsOneWidget);
    expect(find.text('貸款 · 1 筆'), findsOneWidget);
    // Owed from the start, with no sum of its own: still owed, never
    // 沒有欠款 beside 欠你 1,200.
    expect(find.bySemanticsLabel('Amy，欠你 1,200 元'), findsOneWidget);
    expect(find.textContaining('沒有欠款'), findsNothing);
    await tester.tap(find.text('Amy'));
    await tester.tap(find.text('車貸'));
    expect(b.asked, ['open loans.account amy', 'open loans.account car']);
    semantics.dispose();
  });

  testWidgets('收回 on a row opens the composer on all they owe, and is '
      'read as whose it is', (tester) async {
    final semantics = tester.ensureSemantics();
    final b = book();
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    final collect = tester.getSemantics(find.bySemanticsLabel('收回 Amy 欠的錢'));
    expect(collect.rect.height, greaterThanOrEqualTo(48));
    expect(collect.rect.width, greaterThanOrEqualTo(48));
    await tester.tap(find.text('收回'));
    expect(b.asked, ['compose transfer amy>bank']);
    expect(b.drafted!.amount, 1200);
    semantics.dispose();
  });

  testWidgets('nobody settled but someone put away: the way there is '
      '已封存', (tester) async {
    final b = FakeBook(
      accounts:
          book().openAccounts(AccountKind.receivable) +
          book().openAccounts(AccountKind.loan),
      balances: {'amy': 1200},
      away: ['car'],
    );
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.text('車貸'), findsNothing);
    await tester.tap(find.text('已封存 1 項 ›'));
    expect(b.asked, ['open loans.settled null']);
  });

  testWidgets('one who owes nothing is off the page, behind 已結清; one who '
      'paid back too much stays, with nothing to collect', (tester) async {
    BookAccount person(String id, String name) => BookAccount(
      id: id,
      name: name,
      kind: AccountKind.receivable,
      currency: 'TWD',
    );
    final b = FakeBook(
      accounts: [person('amy', 'Amy'), person('ben', 'Ben')],
      balances: {'amy': -300},
    );
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.text('代墊 · 1 人'), findsOneWidget);
    expect(find.text('你欠 300'), findsOneWidget);
    // The same on top (A56, G36), with no loan to count.
    expect(find.text('300'), findsOneWidget);
    expect(find.text('1 人'), findsOneWidget);
    expect(find.text('收回'), findsNothing);
    expect(find.text('沒有欠款'), findsOneWidget);
    expect(find.text('Ben'), findsNothing);
    await tester.tap(find.text('已結清 1 人 ›'));
    expect(b.asked, ['open loans.settled null']);
  });

  testWidgets('everyone settled: said so, not that nobody was paid for '
      '(A56, G34)', (tester) async {
    final b = FakeBook(accounts: book().openAccounts(AccountKind.receivable));
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.text('已結清 1 人 ›'), findsOneWidget);
    expect(find.text('都還清了'), findsOneWidget);
    expect(find.text('還沒幫人付過錢'), findsNothing);
  });

  testWidgets('one lent money dated ahead is not settled: on the page, '
      'owing nothing yet', (tester) async {
    final b = FakeBook(
      accounts: book().openAccounts(AccountKind.receivable),
      finals: {'amy': 5000},
    );
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.text('代墊 · 1 人'), findsOneWidget);
    // Under 別人欠你 and on the row.
    expect(find.text('沒有欠款'), findsNWidgets(2));
    expect(find.text('收回'), findsNothing);
    expect(find.textContaining('已結清'), findsNothing);
  });

  testWidgets('幫某人付錢: one of the people, picked', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    await tester.tap(find.byType(DashedButton));
    await tester.pumpAndSettle();
    expect(find.text('幫誰付錢？'), findsOneWidget);
    await tester.tap(find.byKey(Keys.choice(0)));
    await tester.pumpAndSettle();
    expect(b.asked, ['compose transfer bank>amy']);
  });

  testWidgets('幫某人付錢: someone new is added first, and a name already '
      'there is that person', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    Future<void> payFor(String name) async {
      await tester.tap(find.byType(DashedButton));
      await tester.pumpAndSettle();
      // After Amy, the last choice: 新增對象.
      await tester.tap(find.byKey(Keys.choice(1)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(Keys.askedText), name);
      await tester.tap(find.byKey(Keys.confirm));
      await tester.pumpAndSettle();
    }

    await payFor('Amy');
    expect(b.asked, ['compose transfer bank>amy']);
    await payFor('Ben');
    expect(b.asked.skip(1), ['addPerson Ben', 'compose transfer bank>new-Ben']);
  });

  testWidgets('幫某人付錢 with nobody yet asks only the name; closed, '
      'nothing is added', (tester) async {
    final b = FakeBook(accounts: const []);
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    await tester.tap(find.byType(DashedButton));
    await tester.pumpAndSettle();
    expect(find.text('對方的名字'), findsOneWidget);
    Navigator.of(tester.element(find.byKey(Keys.askedText))).pop();
    await tester.pumpAndSettle();
    expect(b.asked, isEmpty);
  });

  testWidgets('新增貸款 opens the loan form; back returns', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    await tester.tap(find.byTooltip('新增貸款'));
    expect(b.asked, ['addLoan']);
  });

  testWidgets('nobody and no loan yet: how they come on it', (tester) async {
    final b = FakeBook(accounts: const []);
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.textContaining('還沒幫人付過錢'), findsOneWidget);
    expect(find.byType(DashedButton), findsOneWidget);
    expect(find.textContaining('房貸、信貸或車貸'), findsOneWidget);
  });

  testWidgets('hidden amounts are dots', (tester) async {
    final b = book()..hidden = true;
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.textContaining('1,200'), findsNothing);
    expect(find.textContaining('300,000'), findsNothing);
    // Both ways; the row and the card have theirs in a line.
    expect(find.text('••••'), findsNWidgets(2));
    expect(find.text('欠你 ••••'), findsOneWidget);
    expect(find.text('尚欠 ••••'), findsOneWidget);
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
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    // 4 October - 1 October = 3 days.
    expect(find.text('1 人 · 最久 3 天'), findsOneWidget);
    expect(find.text('欠你 1,200 · 最久 3 天'), findsOneWidget);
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
    await tester.pumpWidget(
      onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
    );
    expect(find.text('欠你 1,200 · 今天借出'), findsOneWidget);
    expect(find.textContaining('0 天'), findsNothing);
    await tester.pumpWidget(
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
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
      await tester.pumpWidget(
        onPhone(DebtsPage(page: b.page(), debts: b, looks: b.looks)),
      );
      expect(find.text('欠你 500 · 期初就欠'), findsOneWidget);
      expect(find.text('1 人 · 期初就欠'), findsOneWidget);
      expect(find.textContaining('今天'), findsNothing);
      expect(find.textContaining('最久'), findsNothing);
      await tester.pumpWidget(
        onPhone(
          PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
        ),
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
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
    );
    expect(find.text('2 筆還沒收回 · 期初就欠'), findsOneWidget);
    expect(find.text('3 天'), findsOneWidget);
  });
}
