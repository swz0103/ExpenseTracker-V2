import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/captures.dart';
import '../support/places.dart';

/// The way to 通知匣 from the tabs.
void main() {
  testWidgets('首頁 always has it, with how many wait; 紀錄 only while some '
      'do', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, book: ledger);
    expect(find.byTooltip('通知匣'), findsOneWidget);
    await go(tester, ['紀錄']);
    expect(find.byTooltip('通知匣'), findsNothing);
    ledger.captureCommands.hear([captureOf('a'), captureOf('b', amount: 30)]);
    await tester.pumpAndSettle();
    expect(find.byTooltip('通知匣，2 筆待處理'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byTooltip('通知匣，2 筆待處理'));
    await tester.pumpAndSettle();
    expect(find.text('末四碼 1234'), findsOneWidget);
  });

  testWidgets('on 紀錄 it follows the book, and goes once none waits', (
    tester,
  ) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, book: ledger);
    ledger.captureCommands.hear([captureOf('a'), captureOf('b', amount: 30)]);
    await tester.pumpAndSettle();
    await go(tester, ['紀錄']);
    for (final id in ['a', 'b']) {
      ledger.captureCommands.ignore([id]);
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('通知匣，1 筆待處理'),
        id == 'a' ? findsOneWidget : findsNothing,
      );
    }
    expect(find.byTooltip('通知匣'), findsNothing);
  });

  testWidgets('投資 has it too, while some wait', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '投資與股息']);
    expect(find.byTooltip('通知匣'), findsNothing);
    ledger.captureCommands.hear([captureOf('a')]);
    await tester.pumpAndSettle();
    await go(tester, ['~通知匣，1 筆待處理']);
    expect(find.text('末四碼 1234'), findsOneWidget);
  });

  testWidgets('what is booked there leaves 首頁 with fewer to do', (
    tester,
  ) async {
    await show(tester, 360, 1, book: previewLedger());
    await go(tester, ['~通知匣，14 筆待處理']);
    await go(tester, ['入帳 2 筆', '~返回']);
    expect(find.byTooltip('通知匣，12 筆待處理'), findsOneWidget);
  });
}
