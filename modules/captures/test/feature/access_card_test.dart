import 'package:design/components/marks.dart';
import 'package:design/components/setting_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/access_card.dart';
import 'package:ledger_captures/src/feature/access_sheet.dart';
import 'package:ledger_captures/src/feature/mail_sheet.dart';

import '../support/screen.dart';

void main() {
  testWidgets('says whether it is on, and opens what is read', (tester) async {
    final access = FakeAccess();
    await onScreen(tester, ListView(children: [AccessCard(access: access)]));
    expect(find.text('沒開'), findsOneWidget);
    access.on = true;
    await tester.pumpAndSettle();
    expect(find.text('開著'), findsOneWidget);
    await tester.tap(find.text('讀刷卡通知'));
    await tester.pumpAndSettle();
    expect(find.byType(NoticeAccessSheet), findsOneWidget);
  });

  testWidgets('is not there where the phone cannot be asked', (tester) async {
    await onScreen(tester, AccessCard(access: FakeAccess(offered: false)));
    expect(find.text('讀刷卡通知'), findsNothing);
  });

  testWidgets('of the mail: whether it is on, being read, or stopped by '
      'something, and opens what is read', (tester) async {
    final mail = FakeMail();
    await onScreen(tester, ListView(children: [MailCard(mail: mail)]));
    expect(find.text('沒開'), findsOneWidget);
    mail.answers = '要重新允許讀信';
    await mail.connect();
    await tester.pump();
    expect(find.text('沒開'), findsOneWidget, reason: 'said on its page');
    mail.answers = null;
    await mail.connect();
    await tester.pump();
    expect(find.text('開著 · 帳單要密碼'), findsOneWidget);
    await mail.openBills('B123456789');
    await tester.pump();
    expect(find.text('帳單密碼不對'), findsOneWidget);
    await mail.openBills(FakeMail.opensBill);
    await tester.pump();
    expect(find.text('開著'), findsOneWidget);
    mail.busy = true;
    await tester.pump();
    expect(find.text('正在讀信'), findsOneWidget);
    mail
      ..busy = false
      ..problem = '要重新允許讀信';
    await tester.pump();
    expect(find.text('要重新允許讀信'), findsOneWidget);
    await tester.tap(find.text('從 Gmail 帶入'));
    await tester.pumpAndSettle();
    expect(find.byType(MailSheet), findsOneWidget);
  });

  testWidgets("of the mail says what the broker's statements lack, once they "
      'are to be read', (tester) async {
    final mail = FakeMail(on: true);
    await onScreen(tester, ListView(children: [MailCard(mail: mail)]));
    expect(find.text('開著 · 帳單要密碼'), findsOneWidget);
    await mail.openTrades('B123456789');
    await tester.pump();
    expect(find.text('證券對帳單密碼不對'), findsOneWidget);
    // As at the next start: the password was not kept.
    mail.trades = MailLock.shut;
    mail.busy = false;
    await tester.pump();
    expect(find.text('證券對帳單要密碼'), findsOneWidget);
    await mail.openBills('B123456789');
    await tester.pump();
    expect(find.text('帳單密碼不對'), findsOneWidget);
    await mail.openBills(FakeMail.opensBill);
    await mail.openTrades(FakeMail.opensTrades);
    await tester.pump();
    expect(find.text('開著'), findsOneWidget);
  });

  testWidgets('of the mail is not there where none is read', (tester) async {
    await onScreen(tester, MailCard(mail: FakeMail(offered: false)));
    expect(find.text('從 Gmail 帶入'), findsNothing);
  });

  testWidgets('刷卡自動入帳 is a switch, off until it is turned on', (tester) async {
    final booking = FakeSelfBooking();
    final sources = CaptureSources(mail: FakeMail(), booking: booking);
    await onScreen(
      tester,
      ListView(children: [SelfBookingCard(sources: sources)]),
    );
    expect(find.text('認得的卡、記過的店'), findsOneWidget);
    for (final (pressed, on) in [
      (find.text('刷卡自動入帳'), true),
      (find.byType(TickSwitch), false),
    ]) {
      await tester.tap(pressed);
      await tester.pumpAndSettle();
      expect(booking.on, on);
      expect(tester.widget<SettingCard>(find.byType(SettingCard)).value, on);
    }
  });

  testWidgets('刷卡自動入帳 is not there where nothing is heard of', (tester) async {
    final notices = FakeAccess(offered: false);
    final mail = FakeMail(offered: false);
    await onScreen(
      tester,
      SelfBookingCard(
        sources: CaptureSources(notices: notices, mail: mail),
      ),
    );
    expect(find.text('刷卡自動入帳'), findsNothing);
  });
}
