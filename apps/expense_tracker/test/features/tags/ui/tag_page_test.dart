import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/keys.dart';
import 'package:design/display/date.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/visit_messages.dart';
import 'package:expense_tracker/src/features/tags/ui/tag_page.dart'
    show tagRowLimit;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// A tag's page and a merchant's in the demo book, with a second tag
/// #旅行 added: their entries, and 改名, 合併到… and 刪除 from the ⋯ (each
/// told with 復原 (D82), a merge or a delete asked first with how many it
/// changes: A56, G27),
/// each kept on the entries themselves.
void main() {
  setUpAll(loadFonts);

  late Ledger ledger;

  /// The demo book with two trips tagged #旅行.
  Ledger book() {
    final book = demoLedger();
    for (final (id, day, amount) in [
      ('trip-1', 20, 2400),
      ('trip-2', 22, 900),
    ]) {
      book.entryCommands.add(
        Entry(
          id: id,
          date: DateTime.utc(2026, 9, day),
          type: EntryType.expense,
          amount: amount,
          account: 'bank',
          category: '交通通勤',
          note: '高鐵',
          tags: const ['旅行'],
        ),
      );
    }
    return book;
  }

  Future<void> open(WidgetTester tester, List<String> path) async {
    ledger = book();
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家', ...path]);
  }

  /// The ids of the entries carrying [tag].
  Set<String> tagged(String tag) => {
    for (final e in ledger.entries.all)
      if (e.tags.contains(tag)) e.id,
  };

  /// The ids of the entries at [merchant].
  Set<String> at(String merchant) => {
    for (final e in ledger.entries.all)
      if (e.merchant == merchant) e.id,
  };

  /// Types [name] in the rename sheet and presses 完成 on the keyboard.
  Future<void> rename(WidgetTester tester, String name) async {
    await go(tester, ['~更多選項', '改名']);
    await tester.enterText(find.byType(TextField), name);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  testWidgets('a tag with more entries than its page lists says where '
      'the rest are', (tester) async {
    ledger = demoLedger();
    for (var i = 0; i < tagRowLimit + 1; i++) {
      ledger.entryCommands.add(
        Entry(
          id: 'coffee-$i',
          date: DateTime.utc(2026, 9, 1 + i % 28),
          type: EntryType.expense,
          amount: 100,
          account: 'bank',
          category: '交通通勤',
          tags: const ['咖啡'],
        ),
      );
    }
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家', '#咖啡']);
    expect(find.text('紀錄 · ${tagRowLimit + 1} 筆'), findsOneWidget);
    final note = find.text(onlyLatestWords(tagRowLimit, '咖啡'));
    await tester.scrollUntilVisible(note, 2000);
    expect(note, findsOneWidget);
  });

  testWidgets('a tag\'s page lists its entries, and one tapped opens', (
    tester,
  ) async {
    await open(tester, ['#旅行']);
    expect(find.text('#旅行'), findsWidgets);
    expect(find.text('紀錄 · 2 筆'), findsOneWidget);
    expect(find.text('9/22'), findsOneWidget);
    expect(find.text('9/20'), findsOneWidget);
    // Its category, the icon says; to a screen reader it is read out.
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('交通通勤，9/22')), findsOneWidget);
    semantics.dispose();
    await go(tester, ['高鐵']);
    expect(find.byKey(Keys.discard), findsOneWidget, reason: 'the entry');
  });

  testWidgets('a tag\'s categories are each said as a whole percent of '
      'what it spent (review 16: percent call sites)', (tester) async {
    ledger = book()
      ..entryCommands.add(
        Entry(
          id: 'trip-3',
          date: DateTime.utc(2026, 9, 21),
          type: EntryType.expense,
          amount: 1100,
          account: 'bank',
          category: '居家生活',
          tags: const ['旅行'],
        ),
      );
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家', '#旅行']);
    // 2,400 + 900 = 3,300 on 交通通勤 and 1,100 on 居家生活, of 4,400:
    // 75% and 25%.
    expect(find.text('交通通勤 75%'), findsOneWidget);
    expect(find.text('居家生活 25%'), findsOneWidget);
  });

  testWidgets('改名 a tag moves its entries to the new name, a # typed '
      'before it left out', (tester) async {
    await open(tester, ['#旅行']);
    final trips = tagged('旅行');
    await rename(tester, '#出遊');
    expect(tagged('旅行'), isEmpty);
    expect(tagged('出遊'), trips);
    expect(find.text('#出遊'), findsWidgets, reason: 'its page now');
  });

  testWidgets('改名 to a tag already used merges once asked, with 復原 (D82)', (
    tester,
  ) async {
    await open(tester, ['#旅行']);
    final trips = tagged('旅行');
    final home = tagged('家用');
    await rename(tester, '家用');
    expect(find.text('把「#旅行」合併到「#家用」？'), findsOneWidget);
    expect(find.text('2 筆'), findsOneWidget);
    expect(tagged('旅行'), trips, reason: 'nothing before the yes');
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(tagged('旅行'), isEmpty);
    expect(tagged('家用'), {...trips, ...home});
    expect(find.text('已把「#旅行」合併到「#家用」'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(tagged('旅行'), trips);
    expect(tagged('家用'), home);
  });

  testWidgets('改名 to the same name changes nothing', (tester) async {
    await open(tester, ['#旅行']);
    final trips = tagged('旅行');
    await rename(tester, '旅行');
    expect(tagged('旅行'), trips);
    expect(find.byKey(Keys.snack('復原')), findsNothing);
  });

  testWidgets('合併到… picks another tag and moves the entries there', (
    tester,
  ) async {
    await open(tester, ['#家用']);
    final both = {...tagged('旅行'), ...tagged('家用')};
    await go(tester, ['~更多選項', '合併到…']);
    expect(find.text('合併到'), findsOneWidget);
    await go(tester, ['^#旅行']);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(tagged('家用'), isEmpty);
    expect(tagged('旅行'), both);
    expect(find.text('#旅行'), findsWidgets, reason: 'opened on the one kept');
    expect(find.text('已把「#家用」合併到「#旅行」'), findsOneWidget);
  });

  testWidgets('刪除標籤 takes the tag off its entries and keeps them; 復原 '
      'puts it back', (tester) async {
    await open(tester, ['#旅行']);
    final trips = tagged('旅行');
    final count = ledger.entries.all.length;
    await go(tester, ['~更多選項', '刪除標籤']);
    // No to the question: nothing is changed.
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    expect(tagged('旅行'), trips);
    await go(tester, ['~更多選項', '刪除標籤']);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(tagged('旅行'), isEmpty);
    expect(ledger.entries.all.length, count);
    expect(find.text('紀錄 · 2 筆'), findsNothing, reason: 'back on 標籤');
    expect(find.text('已刪除「#旅行」'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(tagged('旅行'), trips);
  });

  testWidgets('a merchant\'s page says how often, when last and first', (
    tester,
  ) async {
    await open(tester, ['星巴克']);
    final visits = at('星巴克').length;
    expect(find.text('去過 $visits 次', findRichText: true), findsOneWidget);
    final first = [
      for (final e in ledger.entries.all)
        if (e.merchant == '星巴克') e.date,
    ].reduce((a, b) => a.isBefore(b) ? a : b);
    expect(find.text('最近 10/4 · 第一次 ${formatYMd(first)}'), findsOneWidget);
    expect(find.text('紀錄'), findsWidgets);
  });

  testWidgets('改名 a merchant to another merges them once asked', (
    tester,
  ) async {
    await open(tester, ['星巴克']);
    final both = {...at('星巴克'), ...at('家樂福')};
    await rename(tester, '家樂福');
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(at('星巴克'), isEmpty);
    expect(at('家樂福'), both);
    expect(find.text('已把「星巴克」合併到「家樂福」'), findsOneWidget);
  });

  testWidgets('刪除商家 takes the merchant off its entries; 復原 puts it '
      'back', (tester) async {
    await open(tester, ['看全部', 'Apple']);
    final apple = at('Apple');
    await go(tester, ['~更多選項', '刪除商家']);
    expect(find.text('刪除「Apple」？'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(at('Apple'), isEmpty);
    expect(
      ledger.entries.all.where((e) => e.note == 'iPhone 17'),
      hasLength(1),
    );
    expect(find.text('已刪除「Apple」'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(at('Apple'), apple);
  });

  testWidgets('a US\$ entry reads as US\$ on its tag\'s page and its '
      'merchant\'s, never as NT\$ cents (review 41 #2)', (tester) async {
    ledger = book();
    ledger.accountCommands.addAccount(
      const Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
    );
    ledger.entryCommands.add(
      Entry(
        id: 'diner',
        date: DateTime.utc(2026, 9, 25),
        type: EntryType.expense,
        // US\$12.50, worth NT\$401 that day.
        amount: 1250,
        home: 401,
        account: 'usd',
        category: '飲食日常',
        merchant: 'Diner',
        note: '早餐',
        tags: const ['美國行'],
      ),
    );
    for (final path in [
      ['#美國行'],
      ['看全部', 'Diner'],
    ]) {
      await show(tester, 390, 1, book: ledger);
      await go(tester, ['更多', '標籤與商家', ...path]);
      expect(find.text('−USD 12.50'), findsOneWidget, reason: '$path');
      expect(find.text('1,250'), findsNothing, reason: '$path');
    }
  });

  testWidgets('review 88, R88-5: a tag only on 預定 entries is listed, '
      'counted, opened and offered to merge into', (tester) async {
    ledger = book();
    for (final tag in ledger.nameService.tags) {
      ledger.entryCommands.renameTag(tag, '');
    }
    ledger.entryCommands.add(
      Entry(
        id: 'plan',
        date: ledger.today.add(const Duration(days: 30)),
        type: EntryType.expense,
        amount: 30000,
        account: 'bank',
        category: '交通通勤',
        note: '機票',
        tags: const ['日本'],
      ),
    );
    expect(ledger.nameService.tagStats, isEmpty);
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家']);
    expect(find.textContaining('同一趟旅行或計畫'), findsNothing);
    expect(find.text('#日本'), findsOneWidget);
    await go(tester, ['#日本']);
    expect(find.text('紀錄 · 1 筆'), findsOneWidget);
  });

  testWidgets('review 94, R94-5: a merchant only on 預定 entries is listed, '
      'opened and merged into', (tester) async {
    ledger = book();
    ledger.entryCommands.add(
      Entry(
        id: 'bill',
        date: ledger.today.add(const Duration(days: 20)),
        type: EntryType.expense,
        amount: 1800,
        account: 'bank',
        category: '交通通勤',
        merchant: '台電',
      ),
    );
    expect(ledger.nameService.merchantStats.any((m) => m.$1 == '台電'), isFalse);
    expect(ledger.nameService.merchants, contains('台電'));
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家', '看全部', '台電']);
    expect(find.text('紀錄'), findsWidgets);
    expect(find.textContaining('1,800'), findsWidgets);
    // Not been yet: 0 visits and the day it is planned for (R97-3).
    expect(
      find.text(
        visitsLine(
          today: ledger.today,
          next: ledger.today.add(const Duration(days: 20)),
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('去過 0 次', findRichText: true), findsOneWidget);
    // Another renamed to it: merged, and said so.
    await go(tester, ['~返回']);
    await go(tester, ['星巴克']);
    final both = {...at('星巴克'), ...at('台電')};
    await rename(tester, '台電');
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(at('台電'), both);
    expect(find.text('已把「星巴克」合併到「台電」'), findsOneWidget);
  });

  testWidgets('review 97, R97-6: a merchant\'s leading # is its own: 完成 '
      'unchanged renames nothing', (tester) async {
    ledger = book();
    ledger.entryCommands.renameMerchant('星巴克', '#1 咖啡');
    final mine = at('#1 咖啡');
    expect(mine, isNotEmpty);
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家', '#1 咖啡']);
    await go(tester, ['~更多選項', '改名']);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(at('#1 咖啡'), mine);
    expect(at('1 咖啡'), isEmpty);
  });

  testWidgets('review 100, R100-5: a rename into a merchant only on income '
      'is told as the merge it is', (tester) async {
    ledger = book();
    ledger.entryCommands.add(
      Entry(
        id: 'pay',
        date: ledger.today,
        type: EntryType.income,
        amount: 50000,
        account: 'bank',
        category: ledger.categories.forEntries(income: true).first.name,
        merchant: '公司',
      ),
    );
    final both = {...at('星巴克'), ...at('公司')};
    await show(tester, 390, 1, book: ledger);
    await go(tester, ['更多', '標籤與商家', '星巴克']);
    await rename(tester, '公司');
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(at('公司'), both);
    expect(find.text('已把「星巴克」合併到「公司」'), findsOneWidget);
  });
}
