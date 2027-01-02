import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/statements_sheet.dart';

import '../support/screen.dart';

void main() {
  Future<void> open(WidgetTester tester, FakeMail mail) async {
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showStatementsAccess(context, mail),
          child: const Text('打開'),
        ),
      ),
    );
    await tester.tap(find.text('打開'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String password) async {
    await tester.enterText(find.byType(TextField), password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  testWidgets('it says what is read before it is turned on, and takes a '
      'password of its own', (tester) async {
    final mail = FakeMail(on: true);
    await open(tester, mail);
    for (final said in [
      '只讀國泰證券的日對帳單',
      '每一筆都等你按才入帳',
      '密碼只存在這支手機，不進備份',
      '身分證字號或統一編號',
    ]) {
      expect(find.text(said), findsOneWidget, reason: said);
    }
    // Nothing to let go of yet, and no other password to offer.
    expect(find.text('不讀對帳單'), findsNothing);
    expect(find.text('用信用卡帳單的密碼'), findsNothing);
    mail.tradesFound = 3;
    await type(tester, FakeMail.opensTrades);
    expect(mail.asked, ['openTrades ${FakeMail.opensTrades}']);
    expect(mail.bill, MailLock.shut);
    expect(find.byType(StatementsSheet), findsNothing);
    expect(find.text('讀到 3 筆股票交易，在通知匣等你確認'), findsOneWidget);
  });

  testWidgets("the bill's password is offered, and taken by a tap alone", (
    tester,
  ) async {
    final mail = FakeMail(on: true)..bill = MailLock.open;
    await open(tester, mail);
    expect(mail.asked, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    await tester.tap(find.text('用信用卡帳單的密碼'));
    await tester.pumpAndSettle();
    expect(mail.asked, ['openTradesAsBills']);
    expect(find.byType(StatementsSheet), findsNothing);
    expect(find.text('沒有新的日對帳單，收到就會讀'), findsOneWidget);
  });

  testWidgets('a wrong one is said where it is typed again, or the reading '
      'stopped', (tester) async {
    final mail = FakeMail(on: true)..bill = MailLock.open;
    await open(tester, mail);
    await type(tester, 'B123456789');
    expect(find.text('密碼不對'), findsOneWidget);
    expect(mail.bill, MailLock.open);
    await tester.tap(find.text('不讀對帳單'));
    await tester.pumpAndSettle();
    expect(mail.asked.last, 'openTrades null');
    expect((mail.tradesOn, mail.bill), (false, MailLock.open));
    expect(find.byType(StatementsSheet), findsNothing);
  });

  testWidgets('one kept is never shown, and is let go of', (tester) async {
    final mail = FakeMail(on: true)
      ..bill = MailLock.open
      ..tradesOn = true
      ..trades = MailLock.open;
    await open(tester, mail);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('用信用卡帳單的密碼'), findsNothing);
    await tester.tap(find.text('不讀對帳單'));
    await tester.pumpAndSettle();
    expect(mail.asked, ['openTrades null']);
  });

  testWidgets('what Gmail said no to is not told as no statement', (
    tester,
  ) async {
    final mail = FakeMail(on: true)..problem = 'Gmail 沒有給信，稍後再試';
    await open(tester, mail);
    await type(tester, FakeMail.opensTrades);
    expect(find.textContaining('沒有新的日對帳單'), findsNothing);
  });

  test('how many trades were read', () {
    expect(CaptureWords.tradesFound(0), '沒有讀到股票交易，原因在通知匣');
    expect(CaptureWords.tradesFound(1), '讀到 1 筆股票交易，在通知匣等你確認');
  });
}
