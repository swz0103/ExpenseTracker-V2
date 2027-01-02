import 'package:design/glyphs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/lock_sheet.dart';

import '../support/screen.dart';

/// What the sheets of the bills and of the statements have alike
/// (bill_sheet_test.dart, statements_sheet_test.dart).
void main() {
  test('what the line that leads here says', () {
    expect(MailLock.values.map(lockWords), ['要密碼', '密碼不對', '密碼設好了']);
  });

  testWidgets('it follows the lock it is of, and no other', (tester) async {
    final mail = FakeMail(on: true)..bill = MailLock.wrong;
    await onScreen(
      tester,
      LockSheet(
        mail: mail,
        title: '示範',
        facts: const [(Glyph.shield, '說明')],
        hint: '提示',
        read: '讀',
        forget: '不讀',
        lockOf: (mail) => mail.trades,
        open: (mail, password) => mail.openTrades(password),
        found: (_) => null,
      ),
    );
    expect(find.text('密碼不對'), findsNothing);
    await mail.openTrades('B123456789');
    await tester.pump();
    expect(find.text('密碼不對'), findsOneWidget);
    await mail.openTrades(FakeMail.opensTrades);
    await tester.pump();
    expect(find.text('密碼不對'), findsNothing);
    expect(mail.bill, MailLock.wrong);
    expect(find.text('不讀'), findsOneWidget);
  });
}
