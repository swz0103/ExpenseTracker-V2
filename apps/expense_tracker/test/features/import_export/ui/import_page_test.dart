import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter/services.dart';
import 'package:expense_tracker/src/core/messages/import_messages.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// D82: an import is not asked about first; the note says how many came
/// in, and its 復原 takes all of it back, the accounts and categories it
/// added with it.
void main() {
  const csv =
      '日期,類型,金額,帳戶,分類,商家,標籤,備註\n'
      '2026-10-01,支出,120,隨身現金,飲食日常,早餐店,家用,蛋餅\n'
      '2026-10-01,收入,500,新的帳戶,新的分類,,,紅包\n';

  testWidgets('匯入 adds at once; 復原 takes it all back', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{'text': csv}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final ledger = demoLedger();
    final entries = ledger.entries.length;
    final accounts = ledger.accounts.all.length;
    final categories = ledger.categories.all.length;
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '設定', '匯入與匯出', 'CSV 檔案', '貼上', '匯入 2 筆']);
    expect(ledger.entries.length, entries + 2);
    expect(ledger.accounts.all, hasLength(accounts + 1));
    expect(find.text('已匯入 2 筆紀錄'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.entries.length, entries);
    expect(ledger.accounts.all, hasLength(accounts));
    expect(ledger.categories.all, hasLength(categories));
    expect(ledger.trash.all, isEmpty);
  });

  testWidgets('R5/D123: a row worth at home at today\'s rate says so', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{
              'text': '日期,類型,金額,帳戶,分類\n2020-01-02,支出,10,美元,飲食日常\n',
            }
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final ledger = demoLedger()
      ..accountCommands.addAccount(
        const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      );
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '設定', '匯入與匯出', 'CSV 檔案', '貼上']);
    // No board kept on or before 2020-01-02: today's rate stands in.
    expect(find.text('飲食日常 · 新台幣金額以今日匯率估算'), findsOneWidget);
  });

  testWidgets('D139: the preview says how the file writes its 支出, and '
      'a tap reads it the other way (review 70, 2)', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{'text': '日期,類型,金額,帳戶\n2026-10-01,支出,-300,銀行\n'}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await show(tester, 360, 1, book: demoLedger());
    await go(tester, ['更多', '設定', '匯入與匯出', 'CSV 檔案', '貼上']);
    // One negative 支出 is no evidence of a signed file: plain.
    final plain = find.textContaining(plainSpendingWords, findRichText: true);
    expect(plain, findsOneWidget);
    expect(
      find.textContaining(flipSpendingWords(signed: true), findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.byKey(Keys.importFlipSigns));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(signedSpendingWords, findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining(flipSpendingWords(signed: false), findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.byKey(Keys.importFlipSigns));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(plainSpendingWords, findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('略過 N 行 ⓘ opens the panel of the lines left out and why, '
      'and 知道了 closes it', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{
              'text':
                  '日期,類型,金額,帳戶\n'
                  '2026-10-01,支出,120,銀行\n'
                  '看不懂,支出,80,銀行\n',
            }
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await show(tester, 360, 1, book: demoLedger());
    await go(tester, ['更多', '設定', '匯入與匯出', 'CSV 檔案', '貼上']);
    await go(tester, ['略過 1 行 ⓘ']);
    expect(find.text(importSkippedTitle(1)), findsOneWidget);
    expect(find.text(importSkippedDetail), findsOneWidget);
    expect(find.textContaining('第 3 行'), findsOneWidget);
    expect(find.text(duplicateRules), findsOneWidget);
    await go(tester, ['知道了']);
    expect(find.text(importSkippedTitle(1)), findsNothing);
  });

  testWidgets('a flip of the reading keeps the lines left out (review 73 '
      '#5)', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{
              'text':
                  '日期,類型,金額,帳戶,備註\n'
                  '2026-10-01,支出,-300,銀行,早餐\n'
                  '2026-10-02,支出,-80,銀行,午餐\n',
            }
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await show(tester, 360, 1, book: demoLedger());
    await go(tester, ['更多', '設定', '匯入與匯出', 'CSV 檔案', '貼上']);
    expect(find.text('匯入 2 筆'), findsOneWidget);
    await go(tester, ['早餐']);
    expect(find.text('匯入 1 筆'), findsOneWidget);
    await tester.tap(find.byKey(Keys.importFlipSigns));
    await tester.pumpAndSettle();
    expect(find.text('匯入 1 筆'), findsOneWidget);
  });
}
