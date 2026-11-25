import 'package:design/keys.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_loans/feature/person_page.dart';
import 'package:shell/book.dart';

import '../support/fake_book.dart';

void main() {
  final lunch = transfer(
    'lunch',
    DateTime.utc(2026, 9, 4),
    800,
    from: 'bank',
    to: 'amy',
    note: '午餐',
  );

  FakeBook book({int balance = 800, bool dealings = true}) => FakeBook(
    accounts: const [
      BookAccount(
        id: 'amy',
        name: 'Amy',
        kind: AccountKind.receivable,
        currency: 'TWD',
      ),
      BookAccount(
        id: 'bank',
        name: '銀行',
        kind: AccountKind.bank,
        currency: 'TWD',
      ),
    ],
    balances: {'amy': balance},
    entries: {
      if (dealings) 'amy': [lunch],
    },
    owed: {
      if (balance > 0) 'amy': [(lunch, balance)],
    },
  );

  testWidgets('what they owe, sum by sum, with its days; 收回 and 幫忙付 '
      'open the composer', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
    );
    expect(find.text('還欠你'), findsOneWidget);
    expect(find.text('午餐'), findsWidgets);
    // 4 October - 4 September = 30 days.
    expect(find.text('30 天'), findsWidgets);
    await tester.tap(find.text('收回'));
    await tester.tap(find.text('幫忙付'));
    expect(b.asked, ['compose transfer amy>bank', 'compose transfer bank>amy']);
  });

  testWidgets('a sum partly paid back says what is left of how much', (
    tester,
  ) async {
    final b = FakeBook(
      accounts: [
        ...book().openAccounts(AccountKind.receivable),
        ...book().openAccounts(AccountKind.bank),
      ],
      balances: {'amy': 300},
      entries: {
        'amy': [lunch],
      },
      owed: {
        'amy': [(lunch, 300)],
      },
    );
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
    );
    expect(find.textContaining('部分收回 · 共 800'), findsOneWidget);
    await tester.tap(find.textContaining('部分收回 · 共'));
    expect(b.asked, ['show lunch']);
  });

  testWidgets('封存 someone who still owes asks first, then settles', (
    tester,
  ) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
    );
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('封存'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(b.asked, ['settle amy 800', 'back']);
  });

  testWidgets('刪除 someone with nothing recorded removes them, with 復原', (
    tester,
  ) async {
    final b = book(balance: 0, dealings: false);
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
    );
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除'));
    await tester.pump();
    expect(b.asked, ['remove amy', 'back']);
  });

  testWidgets('改名 keeps the new name', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'amy')),
    );
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('改名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(Keys.askedText), 'Ann');
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(b.asked, ['rename amy Ann']);
  });

  testWidgets('one gone closes the page', (tester) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(PersonPage(page: b.page(), debts: b, personId: 'gone')),
    );
    await tester.pump();
    expect(b.asked, ['back']);
  });
}
