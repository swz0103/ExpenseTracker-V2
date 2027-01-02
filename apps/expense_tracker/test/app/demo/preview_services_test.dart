import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/preview_services.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart' show MailLock;

import '../../support/places.dart' show go;

/// The web preview keeps no file: saving one says so, rather than seeming
/// to do nothing.
void main() {
  testWidgets('匯出一份 in the preview says it keeps no file', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: BackupSection(
              backupManager: DemoBackupManager(),
              preferences: BackupSettings(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await go(tester, ['^匯出一份']);
    expect(find.textContaining('網頁預覽不會產生檔案'), findsOneWidget);
  });

  test('讀刷卡通知 is turned on and off by going to its settings', () async {
    final notices = DemoNotices();
    addTearDown(notices.dispose);
    var told = 0;
    notices.addListener(() => told++);
    expect((notices.offered, notices.on), (true, true));
    await notices.openSettings();
    expect((notices.on, told), (false, 1));
  });

  test('從 Gmail 帶入 is off until turned on, with no Google to ask', () async {
    final mail = DemoMail();
    addTearDown(mail.dispose);
    var told = 0;
    mail.addListener(() => told++);
    expect((mail.offered, mail.on, mail.busy), (true, false, false));
    expect((mail.problem, mail.stuck), (null, false));
    await mail.connect();
    expect((mail.on, told), (true, 1));
    expect(mail.bill, MailLock.shut);
    await mail.openBills('A123456789');
    expect((mail.bill, told), (MailLock.open, 2));
    await mail.disconnect();
    expect((mail.on, mail.bill, told), (false, MailLock.shut, 3));
  });

  test('its broker\'s statements are off until turned on too', () async {
    final mail = DemoMail();
    addTearDown(mail.dispose);
    await mail.connect();
    expect((mail.tradesOn, mail.trades), (false, MailLock.shut));
    await mail.openTrades('A123456789');
    expect((mail.tradesOn, mail.trades), (true, MailLock.open));
    expect(mail.tradesFound, isNull);
    await mail.openTrades(null);
    expect(mail.tradesOn, isFalse);
    await mail.openTradesAsBills();
    expect(mail.tradesOn, isTrue);
    await mail.disconnect();
    expect(mail.trades, MailLock.shut);
  });
}
