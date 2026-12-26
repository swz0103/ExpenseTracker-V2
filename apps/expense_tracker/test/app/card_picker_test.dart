import 'package:design/keys.dart';
import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// Which card a purchase was on, asked from 通知匣.
void main() {
  Future<Ledger> ask(WidgetTester tester) async {
    final ledger = previewLedger();
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['~通知匣，14 筆待處理', '選卡片']);
    return ledger;
  }

  testWidgets('one of the book\'s takes the digits, and its purchases', (
    tester,
  ) async {
    final ledger = await ask(tester);
    // Its name heads its own card on the page behind, too.
    await go(tester, ['^日常信用卡']);
    // Beside those it is known by already (A56, G30).
    expect(ledger.account('card').fours, ['1234', '5678']);
    expect(find.text('以後末四碼 5678 就記在「日常信用卡」'), findsOneWidget);
  });

  testWidgets('none of them leaves the purchases out', (tester) async {
    final ledger = await ask(tester);
    final waiting = ledger.captures.waiting.length;
    await go(tester, ['^都略過']);
    expect(ledger.captures.waiting, hasLength(waiting - 1));
  });

  testWidgets('a new one made there and then takes them', (tester) async {
    final ledger = await ask(tester);
    await go(tester, ['新增信用卡']);
    // The digits it is made for are there already (A56, G03).
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(Keys.accountLastFour),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      '5678',
    );
    await tester.enterText(find.byType(TextField).first, '旅遊卡');
    await go(tester, ['^儲存']);
    final made = ledger.accounts.all.singleWhere((a) => a.name == '旅遊卡');
    expect((made.kind, made.lastFour), (AccountKind.card, '5678'));
  });

  testWidgets('a new one given up changes nothing', (tester) async {
    final ledger = await ask(tester);
    final accounts = ledger.accounts.all.length;
    final waiting = ledger.captures.waiting.length;
    await go(tester, ['新增信用卡']);
    await tester.tapAt(const Offset(180, 8));
    await tester.pumpAndSettle();
    expect(ledger.accounts.all, hasLength(accounts));
    expect(ledger.captures.waiting, hasLength(waiting));
  });

  testWidgets('what pays the e-invoices is asked once, and is one that can '
      'pay NT\$', (tester) async {
    final ledger = previewLedger();
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['~通知匣，14 筆待處理', '選帳戶']);
    expect(find.text('這些發票從哪個帳戶付'), findsOneWidget);
    await go(tester, ['^隨身現金', '入帳 11 筆', '~返回']);
    final paid = [
      for (final e in ledger.entries.all)
        if (e.mark == EntryMark.invoice && e.account == 'cash') e,
    ];
    expect(paid, hasLength(9));
    expect(
      paid.map((e) => (e.merchant, e.amount, e.note)),
      contains(('路易莎咖啡', 95, '美式咖啡 發票 EF10000001')),
    );
  });
}
