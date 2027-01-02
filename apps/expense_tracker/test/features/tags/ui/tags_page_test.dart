import 'package:design/keys.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/tags/ui/merchant_bars.dart';
import 'package:expense_tracker/src/features/tags/ui/tag_summary_blocks.dart';
import 'package:expense_tracker/src/features/tags/ui/tag_tiles.dart';
import 'package:expense_tracker/src/features/tags/ui/tags_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// 標籤與商家 in the demo book: tags of 2025 and 2026, eight merchants.
void main() {
  setUpAll(loadFonts);

  Future<Ledger> open(WidgetTester tester, {Ledger? book}) async {
    final ledger = book ?? demoLedger();
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家']);
    return ledger;
  }

  List<String> bars(WidgetTester tester) => [
    for (final bar in tester.widgetList<MerchantBar>(find.byType(MerchantBar)))
      bar.merchant.name,
  ];

  testWidgets('one page: the latest tag, this year\'s tags, then the '
      'merchants visited most', (tester) async {
    final ledger = await open(tester);
    double top(Finder part) => tester.getTopLeft(part.first).dy;
    expect(find.byType(TagSummaryCard), findsOneWidget);
    expect(
      top(find.byType(TagTiles)),
      greaterThan(top(find.byType(TagSummaryCard))),
    );
    expect(
      top(find.byType(MerchantBar)),
      greaterThan(top(find.byType(TagTiles))),
    );
    expect(bars(tester), [
      for (final (name, _, _) in ledger.nameService.merchantStats.take(
        TagsPage.firstMerchants,
      ))
        name,
    ]);
  });

  testWidgets('2025 › shows that year\'s tags, ‹ 2026 this year\'s again', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('#日本旅遊'), findsNothing);
    await go(tester, ['看 2025 年的標籤']);
    expect(find.text('#日本旅遊'), findsOneWidget);
    expect(find.text('#禮物'), findsNothing);
    await go(tester, ['看 2026 年的標籤']);
    expect(find.text('#日本旅遊'), findsNothing);
    expect(find.text('#禮物'), findsOneWidget);
  });

  testWidgets('金額 puts the merchants by spending; 看全部 lists every one', (
    tester,
  ) async {
    final ledger = await open(tester);
    final stats = ledger.nameService.merchantStats;
    await go(tester, ['金額']);
    final bySpending = [...stats]..sort((a, b) => b.$3.compareTo(a.$3));
    expect(bars(tester), [for (final (name, _, _) in bySpending.take(5)) name]);
    await go(tester, ['看全部 ${stats.length} 家']);
    expect(bars(tester), [for (final (name, _, _) in bySpending) name]);
    await go(tester, ['只看前']);
    expect(bars(tester), hasLength(TagsPage.firstMerchants));
  });

  testWidgets('search finds tags of any year and merchants, each under its '
      'heading; closed, the page is back', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await go(tester, ['~搜尋標籤和商家']);
    await tester.enterText(find.byType(TextField), '家');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('標籤，1 個'), findsOneWidget);
    expect(find.bySemanticsLabel('商家，1 個'), findsOneWidget);
    expect(find.text('#家用'), findsOneWidget);
    expect(bars(tester), ['家樂福']);
    expect(find.byType(TagSummaryCard), findsNothing);
    await tester.enterText(find.byType(TextField), '#日本');
    await tester.pumpAndSettle();
    expect(find.text('#日本旅遊'), findsOneWidget);
    expect(find.text('2 筆'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '沒有這家');
    await tester.pumpAndSettle();
    expect(find.text('找不到「沒有這家」'), findsOneWidget);
    await go(tester, ['~關閉搜尋']);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TagSummaryCard), findsOneWidget);
    // Back closes it too, before it leaves the page.
    await go(tester, ['~搜尋標籤和商家']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TagsPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TagsPage), findsNothing);
    semantics.dispose();
  });

  testWidgets('what is found starts at its top, however far down the page '
      'was', (tester) async {
    await show(tester, 390, 1, height: 700);
    await go(tester, ['更多', '標籤與商家', '~搜尋標籤和商家']);
    await tester.drag(find.byType(TagsPage), const Offset(0, -400));
    await tester.pumpAndSettle();
    // More of them than a screen holds.
    final book = tester.widget<TagsPage>(find.byType(TagsPage)).ledger;
    for (var i = 0; i < 20; i++) {
      book.entryCommands.add(
        Entry(
          id: 'shop-$i',
          date: book.today,
          type: EntryType.expense,
          amount: 100,
          account: 'bank',
          category: '交通通勤',
          merchant: '小店$i',
        ),
      );
    }
    await tester.enterText(find.byType(TextField), '小店');
    await tester.pumpAndSettle();
    expect(find.text('商家  20', findRichText: true), findsOneWidget);
  });

  testWidgets('a new book says why the page is empty, with 記一筆', (
    tester,
  ) async {
    await open(tester, book: newLedger());
    expect(find.byType(MerchantBar), findsNothing);
    expect(find.byKey(Keys.emptyAction('tags')), findsOneWidget);
  });

  testWidgets('with merchants and no tag, the tags\' part says how to '
      'start', (tester) async {
    final book = demoLedger();
    for (final tag in [...book.nameService.tags]) {
      book.entryCommands.renameTag(tag, '');
    }
    await open(tester, book: book);
    expect(find.byType(TagSummaryCard), findsNothing);
    expect(find.textContaining('同一趟旅行的花費'), findsOneWidget);
    expect(find.byType(MerchantBar), findsWidgets);
  });
}
