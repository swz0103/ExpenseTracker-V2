import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/access_card.dart';
import 'package:ledger_captures/src/feature/access_sheet.dart';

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
}
