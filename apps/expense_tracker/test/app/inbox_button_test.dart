import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/captures.dart';
import '../support/places.dart';

/// The way to 通知匣: 首頁 alone has it.
void main() {
  testWidgets('首頁 always has it, with how many wait', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, book: ledger);
    expect(find.byTooltip('通知匣'), findsOneWidget);
    ledger.captureCommands.hear([captureOf('a'), captureOf('b', amount: 30)]);
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    await go(tester, ['~通知匣，2 筆待處理']);
    expect(find.text('末四碼 1234'), findsOneWidget);
  });

  testWidgets('it follows the book, and has no number once none waits', (
    tester,
  ) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, book: ledger);
    ledger.captureCommands.hear([captureOf('a'), captureOf('b', amount: 30)]);
    await tester.pumpAndSettle();
    ledger.captureCommands.ignore(['a']);
    await tester.pumpAndSettle();
    expect(find.byTooltip('通知匣，1 筆待處理'), findsOneWidget);
    ledger.captureCommands.ignore(['b']);
    await tester.pumpAndSettle();
    expect(find.byTooltip('通知匣'), findsOneWidget);
  });

  testWidgets('紀錄 and 投資 leave it to 首頁, however many wait', (tester) async {
    await show(tester, 360, 1, book: previewLedger());
    expect(find.byTooltip('通知匣，14 筆待處理'), findsOneWidget);
    await go(tester, ['紀錄']);
    expect(find.byTooltip('通知匣，14 筆待處理'), findsNothing);
    await go(tester, ['更多', '投資與股息']);
    expect(find.byTooltip('通知匣，14 筆待處理'), findsNothing);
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
