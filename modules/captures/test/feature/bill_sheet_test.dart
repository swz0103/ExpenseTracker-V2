import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/bill_sheet.dart';

import '../support/screen.dart';

void main() {
  Future<void> open(WidgetTester tester, FakeMail mail) async {
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showBillAccess(context, mail),
          child: const Text('打開'),
        ),
      ),
    );
    await tester.tap(find.text('打開'));
    await tester.pumpAndSettle();
  }

  VoidCallback? pressOf(WidgetTester tester, String words) => tester
      .widget<FilledButton>(find.widgetWithText(FilledButton, words))
      .onPressed;

  testWidgets('the password is asked for, hidden, and closes the sheet once it '
      'opens the bill', (tester) async {
    final mail = FakeMail(on: true);
    await open(tester, mail);
    expect(find.text('密碼只存在這支手機，不進備份'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
    expect(pressOf(tester, '讀帳單'), isNull);
    await tester.enterText(find.byType(TextField), FakeMail.opensBill);
    await tester.pumpAndSettle();
    await tester.tap(find.text('讀帳單'));
    await tester.pumpAndSettle();
    expect(mail.asked, ['openBills ${FakeMail.opensBill}']);
    expect(find.byType(BillSheet), findsNothing);
  });

  testWidgets('what the bill held is said as the sheet closes: what is new, '
      'and what was left out as already in the book (A56, G38)', (
    tester,
  ) async {
    final mail = FakeMail(on: true)..billFound = (fresh: 2, known: 27);
    await open(tester, mail);
    await tester.enterText(find.byType(TextField), FakeMail.opensBill);
    await tester.pumpAndSettle();
    await tester.tap(find.text('讀帳單'));
    await tester.pumpAndSettle();
    expect(find.byType(BillSheet), findsNothing);
    expect(find.text('帳單有 2 筆新的，略過記過的 27 筆'), findsOneWidget);
    expect(CaptureWords.billFound(0, 27), '帳單 27 筆都記過了');
    expect(CaptureWords.billFound(3, 0), '帳單有 3 筆新的');
  });

  testWidgets('a wrong one is said where it is typed again', (tester) async {
    final mail = FakeMail(on: true);
    await open(tester, mail);
    await tester.enterText(find.byType(TextField), 'B123456789');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('密碼不對'), findsOneWidget);
    await tester.enterText(find.byType(TextField), FakeMail.opensBill);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(mail.bill, BillLock.open);
    expect(find.byType(BillSheet), findsNothing);
  });

  testWidgets('a blank one is not tried', (tester) async {
    final mail = FakeMail(on: true);
    await open(tester, mail);
    await tester.enterText(find.byType(TextField), '  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(pressOf(tester, '讀帳單'), isNull);
    expect(mail.asked, isEmpty);
  });

  testWidgets('while it is tried there is nothing to press', (tester) async {
    final mail = FakeMail(on: true)
      ..bill = BillLock.open
      ..busy = true;
    await open(tester, mail);
    expect(pressOf(tester, '正在讀信'), isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('one kept is never shown, and is let go of', (tester) async {
    final mail = FakeMail(on: true)..bill = BillLock.open;
    await open(tester, mail);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('不讀帳單'));
    await tester.pumpAndSettle();
    expect(mail.asked, ['openBills null']);
    expect(find.byType(BillSheet), findsNothing);
  });

  test('what the line that leads here says', () {
    expect(BillLock.values.map(lockWords), ['要密碼', '密碼不對', '密碼設好了']);
  });
}
