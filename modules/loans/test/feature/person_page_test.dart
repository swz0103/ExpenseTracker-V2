import 'package:design/keys.dart';
import 'package:flutter/material.dart' show FilledButton, UniqueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_loans/src/feature/person_page.dart';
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
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
    );
    expect(find.text('還欠你'), findsOneWidget);
    expect(find.text('午餐'), findsWidgets);
    // 4 October - 4 September = 30 days.
    expect(find.text('30 天'), findsOneWidget);
    expect(find.text('1 筆還沒收回 · 最久 30 天'), findsOneWidget);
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
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
    );
    // In 還沒收回, and among the dealings.
    expect(find.text('9/4 · 部分收回'), findsNWidgets(2));
    expect(find.text('共 800'), findsOneWidget);
    // What is left of it, there and at the top; and all of it.
    expect(find.text('300'), findsNWidgets(2));
    expect(find.text('800'), findsOneWidget);
    await tester.tap(find.text('共 800'));
    expect(b.asked, ['show lunch']);
  });

  testWidgets('封存 someone who still owes asks first, then settles', (
    tester,
  ) async {
    final b = book();
    await tester.pumpWidget(
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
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
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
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
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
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
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'gone'),
      ),
    );
    await tester.pump();
    expect(b.asked, ['back']);
  });

  testWidgets('a sum named by the spending it was part of; money back in '
      'green; the book owes them', (tester) async {
    final dinner = Entry(
      id: 'dinner',
      date: DateTime.utc(2026, 9, 28),
      type: EntryType.expense,
      amount: 1000,
      account: 'bank',
      category: '飲食',
      merchant: '鼎泰豐',
    );
    final half = transfer(
      'half',
      DateTime.utc(2026, 9, 28),
      500,
      from: 'bank',
      to: 'amy',
    );
    final back = transfer(
      'back',
      DateTime.utc(2026, 9, 30),
      800,
      from: 'amy',
      to: 'bank',
    );
    final b = FakeBook(
      accounts:
          book().openAccounts(AccountKind.receivable) +
          book().openAccounts(AccountKind.bank),
      balances: {'amy': -300},
      entries: {
        'amy': [back, half],
      },
      leads: {'half': dinner},
    );
    await tester.pumpWidget(
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
    );
    expect(find.text('你欠Amy'), findsOneWidget);
    // Nothing to collect: no 收回 to press, only the one that was.
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('幫忙付'), findsOneWidget);
    expect(find.text('鼎泰豐'), findsOneWidget);
    expect(find.text('−800'), findsOneWidget);
    await tester.tap(find.text('鼎泰豐'));
    expect(b.asked, ['show dinner']);
  });

  testWidgets('its figures are read in words, and hidden ones as hidden', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final b = book();
    await tester.pumpWidget(
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
    );
    // The head, without the letter of the name, and each row: in one
    // breath each.
    expect(
      find.bySemanticsLabel('還欠你\n800 元\n1 筆還沒收回 · 最久 30 天'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('午餐\n9/4 · 未收回\n800 元'), findsOneWidget);
    b.hidden = true;
    await tester.pumpWidget(
      onPhone(
        PersonPage(
          key: UniqueKey(),
          page: b.page(),
          debts: b,
          looks: b.looks,
          personId: 'amy',
        ),
      ),
    );
    expect(find.text('800'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('800')), findsNothing);
    expect(find.bySemanticsLabel(RegExp('還欠你\n金額已隱藏')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('刪除 someone the trash still names asks first, then empties '
      'it', (tester) async {
    final b = FakeBook(
      accounts: book().openAccounts(AccountKind.receivable),
      trashed: 2,
    );
    await tester.pumpWidget(
      onPhone(
        PersonPage(page: b.page(), debts: b, looks: b.looks, personId: 'amy'),
      ),
    );
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除'));
    await tester.pumpAndSettle();
    expect(find.text('刪除「Amy」？'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(b.asked, ['discard amy', 'remove amy', 'back']);
  });
}
