import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/access_sheet.dart';

import '../support/screen.dart';

void main() {
  Future<void> open(WidgetTester tester, FakeAccess access) async {
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showNoticeAccess(context, access),
          child: const Text('打開'),
        ),
      ),
    );
    await tester.tap(find.text('打開'));
    await tester.pumpAndSettle();
  }

  testWidgets('says what is read and kept before the phone\'s settings are '
      'opened', (tester) async {
    final access = FakeAccess();
    await open(tester, access);
    expect(find.text('只留下國泰世華的刷卡通知'), findsOneWidget);
    expect(find.text('驗證碼、餘額和其他通知都不留'), findsOneWidget);
    expect(find.text('只存進你的帳本，不傳給任何人'), findsOneWidget);
    expect(access.opened, 0);
    await tester.tap(find.text('去開啟'));
    await tester.pumpAndSettle();
    expect(access.opened, 1);
    expect(find.byType(NoticeAccessSheet), findsNothing);
  });

  testWidgets('a switch the phone will not let be pressed is explained when '
      'asked', (tester) async {
    await open(tester, FakeAccess());
    expect(find.textContaining('允許受限制的設定'), findsNothing);
    await tester.tap(find.text('開關按不下去？'));
    await tester.pumpAndSettle();
    expect(find.textContaining('允許受限制的設定'), findsOneWidget);
  });

  testWidgets('while on, the same page turns it off', (tester) async {
    final access = FakeAccess(on: true);
    await open(tester, access);
    expect(find.text('開關按不下去？'), findsNothing);
    await tester.tap(find.text('去關閉'));
    await tester.pumpAndSettle();
    expect(access.opened, 1);
  });
}
