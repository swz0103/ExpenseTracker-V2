import 'package:design/controls.dart';
import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/settings_page.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/search_messages.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/widgets/entry_tile.dart';
import 'package:expense_tracker/src/core/widgets/search_box.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_page.dart';
import 'package:expense_tracker/src/features/overview/ui/overview.dart';
import 'package:expense_tracker/src/features/search/ui/found_rows.dart';
import 'package:expense_tracker/src/features/search/ui/search_page.dart';
import 'package:expense_tracker/src/features/tags/ui/tag_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';
import '../../../support/seeded_book.dart' show emptyBook;

/// 搜尋 (G1), from the magnifier on 首頁, in the app on the demo book.
void main() {
  final box = find.byType(EditableText);
  final action = find.byKey(Keys.emptyAction('search'));

  Future<void> open(WidgetTester tester, {Ledger? book, String? typed}) async {
    await show(tester, 360, 1, height: 1400, book: book ?? demoLedger());
    await go(tester, ['~${SearchWords.title}', if (typed != null) '=$typed']);
  }

  /// What the pills say, and which one is chosen.
  List<String> pills(WidgetTester tester) => [
    for (final pill in tester.widgetList<ChoicePill>(find.byType(ChoicePill)))
      pill.label,
  ];
  String chosen(WidgetTester tester) => tester
      .widgetList<ChoicePill>(find.byType(ChoicePill))
      .singleWhere((pill) => pill.selected)
      .label;

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('typing searches once it pauses, in every kind; 看全部 leads '
      'to the rest', (tester) async {
    final ledger = demoLedger();
    await open(tester, book: ledger);
    expect(find.byType(ChoicePill), findsNothing, reason: 'nothing typed');
    await tester.enterText(box, '家');
    await tester.pump(searchPause - const Duration(milliseconds: 1));
    expect(find.byType(ChoicePill), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();

    final records = ledger.searchService.search('家').length;
    expect(pills(tester).take(2), [
      SearchWords.pill(
        SearchWords.all,
        records + find.byType(FoundMerchantRow).evaluate().length + 2,
      ),
      SearchWords.pill(SearchWords.records, records),
    ]);
    // The first three records; the merchants; the recurring items found
    // by their name or their category.
    expect(find.byType(EntryTile), findsNWidgets(3));
    expect(find.byType(FoundMerchantRow), findsWidgets);
    expect(find.byType(FoundRecurringRow), findsNWidgets(2));

    // 紀錄 on the same words, under its own tab.
    await go(tester, [SearchWords.seeAllRecords]);
    final page = tester.widget<EntriesPage>(find.byType(EntriesPage));
    expect(page.search, '家');
    expect(find.widgetWithText(TextField, '家'), findsOneWidget);

    // Back to the search as it was, then to 首頁.
    await back(tester);
    expect(tester.widget<EditableText>(box).controller.text, '家');
    expect(find.byType(EntryTile), findsNWidgets(3));
    await back(tester);
    expect(find.byType(OverviewPage), findsOneWidget);
  });

  testWidgets('the 紀錄 tab after 看全部 is the month again', (tester) async {
    await open(tester, typed: '家');
    await go(tester, [SearchWords.seeAllRecords]);
    await tester.tap(find.byKey(Keys.tab(Words.records)));
    await tester.pumpAndSettle();
    expect(find.byType(EntriesPage), findsOneWidget);
    expect(find.widgetWithText(TextField, '家'), findsNothing);
  });

  testWidgets('a kind shows all of it, and what is found opens where it '
      'lives and comes back to that kind', (tester) async {
    await open(tester, typed: '家');
    await go(tester, ['${SearchWords.merchants} ']);
    expect(chosen(tester), startsWith(SearchWords.merchants));
    expect(find.byType(EntryTile), findsNothing);
    await tester.tap(find.byType(FoundMerchantRow).first);
    await tester.pumpAndSettle();
    expect(tester.widget<TagPage>(find.byType(TagPage)).merchant, isTrue);
    await go(tester, ['~${Words.back}']);
    expect(find.byType(SearchPage), findsOneWidget);
    expect(chosen(tester), startsWith(SearchWords.merchants));
  });

  testWidgets('a setting opens its page on it, and back is the search', (
    tester,
  ) async {
    await open(tester, typed: '桌面小工具');
    await tester.tap(find.byType(FoundSettingRow).first);
    await tester.pumpAndSettle();
    final page = tester.widget<SettingsPage>(find.byType(SettingsPage));
    expect(page.part, SettingsDestination.appearance);
    expect(page.sought, isNotNull);
    await go(tester, ['~${Words.back}']);
    expect(find.byType(FoundSettingRow), findsWidgets);
  });

  testWidgets('a record opens its details, a recurring item its form', (
    tester,
  ) async {
    await open(tester, typed: '家用網路');
    await tester.tap(find.byType(FoundRecurringRow).first);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await back(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(SearchPage), findsOneWidget);
    await tester.enterText(box, '週末點心');
    await tester.pump(searchPause);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(EntryTile).first);
    await tester.pumpAndSettle();
    expect(find.byType(Composer), findsOneWidget);
  });

  testWidgets('what is deleted meanwhile leaves the results', (tester) async {
    final ledger = demoLedger();
    await open(tester, book: ledger, typed: '週末點心');
    final before = tester.widgetList(find.byType(EntryTile)).length;
    expect(before, greaterThan(0));
    ledger.entryCommands.removeAll({
      for (final e in ledger.searchService.search('週末點心')) e.id,
    });
    await tester.pumpAndSettle();
    expect(find.byType(EntryTile), findsNothing);
  });

  testWidgets('nothing typed says so with a shop to look for; nothing found '
      'says where it looked, and starts again', (tester) async {
    await open(tester);
    expect(find.text(SearchWords.nothingTyped), findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(FoundMerchantRow), findsWidgets);
    expect(tester.widget<EditableText>(box).controller.text, isNotEmpty);

    await go(tester, ['=沒有這種東西']);
    expect(find.text(SearchWords.nothing('沒有這種東西')), findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(box).controller.text, isEmpty);
    expect(tester.widget<EditableText>(box).focusNode.hasFocus, isTrue);
    expect(find.text(SearchWords.nothingTyped), findsOneWidget);
  });

  testWidgets('a kind with none says how many are elsewhere, one tap away', (
    tester,
  ) async {
    await open(tester, typed: '週末點心');
    await go(tester, ['${SearchWords.settings} ']);
    expect(find.byType(EntryTile), findsNothing);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(chosen(tester), startsWith(SearchWords.all));
    expect(find.byType(EntryTile), findsWidgets);
  });

  testWidgets('a new book has a setting to try', (tester) async {
    await open(tester, book: emptyBook());
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(FoundSettingRow), findsWidgets);
  });

  testWidgets('while amounts are hidden no figure shows, and an amount '
      'typed finds no record until they are shown', (tester) async {
    final ledger = demoLedger()..amounts.toggle();
    await open(tester, book: ledger, typed: '家');
    final semantics = tester.ensureSemantics();
    for (final row in [EntryTile, FoundMerchantRow, FoundRecurringRow]) {
      expect(
        find.descendant(
          of: find.byType(row),
          matching: find.textContaining('••••'),
        ),
        findsWidgets,
        reason: '$row',
      );
      final said = tester.getSemantics(find.byType(row).first).label;
      expect(said, contains('金額已隱藏'), reason: '$row');
      expect(said, isNot(contains('•')), reason: '$row');
    }
    semantics.dispose();

    final amount = ledger.entries.all.first.amount;
    await go(tester, ['=$amount']);
    expect(find.byType(EntryTile), findsNothing);
    expect(find.text(SearchWords.amountsLeftOut), findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(ledger.amounts.hidden, isFalse);
    expect(find.byType(EntryTile), findsWidgets);
  });
}
