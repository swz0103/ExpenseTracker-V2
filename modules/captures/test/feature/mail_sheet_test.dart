import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/bill_sheet.dart';
import 'package:ledger_captures/src/feature/mail_sheet.dart';
import 'package:ledger_captures/src/feature/quiet_row.dart';
import 'package:ledger_captures/src/feature/statements_sheet.dart';

import '../support/screen.dart';

void main() {
  Future<void> open(WidgetTester tester, FakeMail mail) async {
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showMailAccess(context, mail),
          child: const Text('打開'),
        ),
      ),
    );
    await tester.tap(find.text('打開'));
    await tester.pumpAndSettle();
  }

  testWidgets('says what is read before Google asks, and closes once it is '
      'on', (tester) async {
    final mail = FakeMail();
    await open(tester, mail);
    expect(find.text('只讀國泰世華的刷卡信和帳單、財政部的載具信'), findsOneWidget);
    expect(find.text('其他信都不打開，也不寄信、刪信'), findsOneWidget);
    expect(find.text('只存進你的帳本，不傳給任何人'), findsOneWidget);
    expect(find.text('停止讀信'), findsNothing);
    expect(mail.asked, isEmpty);
    await tester.tap(find.text('連結 Gmail'));
    await tester.pumpAndSettle();
    expect(mail.asked, ['connect']);
    expect(find.byType(MailSheet), findsNothing);
  });

  testWidgets("Google's warning is explained when asked", (tester) async {
    await open(tester, FakeMail());
    expect(find.textContaining('進階'), findsNothing);
    await tester.tap(find.text('出現「未經驗證」的畫面？'));
    await tester.pumpAndSettle();
    expect(find.textContaining('按「進階」'), findsOneWidget);
  });

  testWidgets('not allowed, it stays and says so, to be tried again', (
    tester,
  ) async {
    final mail = FakeMail()..answers = '要重新允許讀信';
    await open(tester, mail);
    await tester.tap(find.text('連結 Gmail'));
    await tester.pumpAndSettle();
    expect(find.text('要重新允許讀信'), findsOneWidget);
    expect(find.text('連結 Gmail'), findsOneWidget);
    mail.answers = null;
    await tester.tap(find.text('連結 Gmail'));
    await tester.pumpAndSettle();
    expect(find.byType(MailSheet), findsNothing);
  });

  testWidgets('while on, the same page stops it', (tester) async {
    final mail = FakeMail(on: true);
    await open(tester, mail);
    expect(find.text('連結 Gmail'), findsNothing);
    expect(find.text('出現「未經驗證」的畫面？'), findsNothing);
    await tester.tap(find.text('停止讀信'));
    await tester.pumpAndSettle();
    expect(mail.asked, ['disconnect']);
    expect(find.byType(MailSheet), findsNothing);
  });

  testWidgets("while on, the card's bill is a line of its own", (tester) async {
    final mail = FakeMail(on: true);
    await open(tester, mail);
    expect(find.text('要密碼'), findsOneWidget);
    await tester.tap(find.text('信用卡帳單'));
    await tester.pumpAndSettle();
    expect(find.byType(BillSheet), findsOneWidget);
  });

  testWidgets('off, there is no bill and no statement to open', (tester) async {
    await open(tester, FakeMail());
    expect(find.text('信用卡帳單'), findsNothing);
    expect(find.text('證券對帳單'), findsNothing);
  });

  testWidgets("while on, the broker's statements are offered, and are among "
      'what is read only once turned on', (tester) async {
    final mail = FakeMail(on: true);
    await open(tester, mail);
    Finder line(String value) => find.descendant(
      of: find.ancestor(
        of: find.text('證券對帳單'),
        matching: find.byType(QuietRow),
      ),
      matching: find.text(value),
    );
    expect(line('沒開'), findsOneWidget);
    expect(find.text('只讀國泰世華的刷卡信和帳單、財政部的載具信'), findsOneWidget);
    await mail.openTrades('B123456789');
    await tester.pump();
    expect(line('密碼不對'), findsOneWidget);
    await mail.openTrades(FakeMail.opensTrades);
    await tester.pump();
    expect(line('密碼設好了'), findsOneWidget);
    expect(find.text('只讀國泰世華的刷卡信和帳單、財政部的載具信、國泰證券的日對帳單'), findsOneWidget);
    await tester.tap(find.text('證券對帳單'));
    await tester.pumpAndSettle();
    expect(find.byType(StatementsSheet), findsOneWidget);
  });

  testWidgets('on but stuck, it can be connected again or stopped', (
    tester,
  ) async {
    final mail = FakeMail(on: true)..problem = 'Google 專案還沒開啟 Gmail API';
    await open(tester, mail);
    expect(find.text('Google 專案還沒開啟 Gmail API'), findsOneWidget);
    expect(find.text('重新連結'), findsOneWidget);
    await tester.tap(find.text('停止讀信'));
    await tester.pumpAndSettle();
    expect(mail.asked, ['disconnect']);
  });

  testWidgets('while reading, there is nothing to press', (tester) async {
    final mail = FakeMail(on: true)
      ..problem = '沒有連上，稍後再試'
      ..busy = true;
    await open(tester, mail);
    expect(find.text('沒有連上，稍後再試'), findsNothing);
    expect(find.text('停止讀信'), findsNothing);
    final button = find.widgetWithText(FilledButton, '正在讀信');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    mail
      ..busy = false
      ..problem = null;
    await tester.pumpAndSettle();
    expect(find.text('停止讀信'), findsOneWidget);
  });
}
