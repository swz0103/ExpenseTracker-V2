import 'package:design/haptics.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/model/listed_days.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_search.dart';
import 'package:expense_tracker/src/features/entries/ui/week_fold.dart';
import 'package:design/design_system.dart';
import 'package:design/search_box.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/src/core/messages/record_menu_messages.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';
import '../../../support/seeded_book.dart' show emptyBook;
import '../../../support/period.dart';

/// 紀錄's search: a button opens its box in the kinds' place, what is typed
/// is looked for after a pause in typing, and the box's ✕ takes it away. (The time a search takes on a large book is the timing gate's,
/// test/perf/records_page_gate_test.dart.)
void main() {
  testWidgets('a search waits for a pause in typing, and its ✕ ends it', (
    tester,
  ) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    final field = find.byType(TextField);
    expect(field, findsNothing);
    await go(tester, ['~搜尋紀錄']);
    expect(find.byType(ChoicePill), findsNothing, reason: 'in their place');
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);

    await tester.enterText(field, '午');
    // Not yet: the search waits 250 ms after the last letter.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(EntriesSum), findsNothing);
    expect(find.byType(MonthSwitch), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byType(EntriesSum), findsOneWidget);
    // Every month is searched, so no one month is named (A56, F12).
    expect(find.byType(MonthSwitch), findsNothing);
    expect(find.byType(PeriodName), findsOneWidget);
    expect(find.text('全部月份'), findsOneWidget);

    await tester.tap(
      find.descendant(of: field, matching: find.byType(IconButton)),
    );
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.byType(EntriesSum), findsNothing);
    expect(find.byType(MonthSwitch), findsOneWidget);
    await go(tester, ['~搜尋紀錄']);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  testWidgets('found in any month, a day is headed with its month, and its '
      'year when it is another', (tester) async {
    final semantics = tester.ensureSemantics();
    final ledger = demoLedger();
    for (final (id, date) in [
      ('now', DateTime.utc(2026, 9, 18)),
      ('then', DateTime.utc(2025, 9, 18)),
    ]) {
      ledger.entryCommands.add(
        Entry(
          id: id,
          date: date,
          type: EntryType.expense,
          amount: 120,
          account: 'cash',
          category: '飲食',
          merchant: '河邊小店',
        ),
      );
    }
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    expect(find.text('4'), findsOneWidget);
    await go(tester, ['~搜尋紀錄']);
    await tester.enterText(find.byType(TextField), '河邊');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('9/18'), findsOneWidget);
    expect(find.text('2025/9/18'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^9 月 18 日 週五')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('^2025 年 9 月 18 日 週四')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('another list is seen from its top, where what it lists is '
      'said, with the box still typed in', (tester) async {
    await show(tester, 360, 1, height: 800, book: demoLedger());
    await go(tester, ['紀錄', '<']);
    final list = tester.widget<ListView>(find.byType(ListView)).controller!;
    void scrolled(int by) => list.jumpTo(by.toDouble());

    scrolled(40);
    await tester.tap(find.byTooltip('搜尋紀錄'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '午');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(list.offset, 0);
    expect(
      tester.getRect(find.text('全部月份')).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(PageHeader)).bottom),
    );
    // The same box, so the keyboard stays open.
    final box = tester.widget<TextField>(find.byType(TextField));
    expect(box.focusNode!.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    scrolled(40);
    await tester.tap(find.byTooltip('清除搜尋'));
    await tester.pumpAndSettle();
    expect(list.offset, 0);

    scrolled(40);
    await tester.tap(find.widgetWithText(ChoicePill, '支出'));
    await tester.pumpAndSettle();
    expect(list.offset, 0);
  });

  testWidgets('no card and no line for this week over the list: 首頁 has the '
      'month\'s sums (2026-12-25)', (tester) async {
    await show(tester, 360, 1, height: 800, book: demoLedger());
    await go(tester, ['紀錄']);
    expect(find.byType(HeroCard), findsNothing);
    expect(find.byType(EntriesSum), findsNothing);
    expect(find.text(Words.thisWeek), findsNothing);
    // 10/1 – 10/4 are all of this week, which is open and has no line; a
    // month gone by folds its weeks under one each, all but the newest.
    expect(find.byType(WeekFold), findsNothing);
    await go(tester, ['<']);
    expect(find.byType(WeekFold), findsWidgets);
  });

  testWidgets('a kind\'s pill narrows the list to it; 信用卡 is told what it '
      'came to, as 首頁 does not say', (tester) async {
    await show(tester, 360, 1, height: 800, book: demoLedger());
    await go(tester, ['紀錄', '收入']);
    expect(find.text('十月薪資'), findsOneWidget);
    expect(find.text('週末點心'), findsNothing);
    expect(find.byType(EntriesSum), findsNothing);
    // The kind is told by its own pill, not again by 篩選 or a ✕.
    expect(find.byTooltip('篩選'), findsOneWidget);
    expect(find.byType(EntriesFilterPills), findsNothing);

    await go(tester, ['信用卡']);
    expect(find.text('Spotify Premium'), findsOneWidget);
    expect(find.text('週末點心'), findsNothing);
    // 179 for Spotify, 1,290 and 1,680 (the demo book, 10/2 and 10/3).
    expect(find.text('支出 3,149'), findsOneWidget);
    await go(tester, ['全部']);
    expect(find.text('週末點心'), findsOneWidget);
  });

  testWidgets('a kind chosen on 篩選 slides its pill into sight', (tester) async {
    await show(tester, 320, 1, height: 800, book: demoLedger());
    await go(tester, ['紀錄', '~篩選', '^投資', '套用']);
    final pill = tester.getRect(find.widgetWithText(ChoicePill, '投資'));
    final search = tester.getRect(find.byTooltip('搜尋紀錄'));
    expect(pill.left, greaterThan(0));
    expect(pill.right, lessThanOrEqualTo(search.left));
  });

  testWidgets('D85: a book with nothing written says so, with 記一筆', (
    tester,
  ) async {
    await show(tester, 360, 1, height: 800, book: emptyBook());
    await go(tester, ['紀錄']);
    expect(find.text('還沒有紀錄'), findsOneWidget);
    expect(find.text('沒有符合篩選的紀錄'), findsNothing);
    await tester.tap(find.byKey(Keys.emptyAction('entries')));
    await tester.pumpAndSettle();
    expect(find.byType(Composer), findsOneWidget);
  });

  testWidgets('D117: a month with nothing, in a book with entries in '
      'another, says 這個月還沒有紀錄, with 記一筆', (tester) async {
    final ledger = emptyBook();
    // The book's today is 2026-10-31; its one entry is in September.
    ledger.entryCommands.add(
      Entry(
        id: 'sept',
        date: DateTime.utc(2026, 9, 12),
        type: EntryType.expense,
        amount: 120,
        account: 'cash',
        category: '飲食',
      ),
    );
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    expect(find.text('這個月還沒有紀錄'), findsOneWidget);
    expect(find.text('還沒有紀錄'), findsNothing);
    await tester.tap(find.byKey(Keys.emptyAction('entries')));
    await tester.pumpAndSettle();
    expect(find.byType(Composer), findsOneWidget);
  });

  testWidgets('D85: a search that finds nothing says so, and 清除篩選 '
      'brings the list back', (tester) async {
    await show(tester, 360, 1, height: 800, book: demoLedger());
    await go(tester, ['紀錄']);
    await go(tester, ['~搜尋紀錄']);
    await tester.enterText(find.byType(TextField), '沒有這種東西');
    // Searched once the typing pauses (searchPause), not before.
    await tester.pump(searchPause - const Duration(milliseconds: 1));
    expect(find.text('沒有符合篩選的紀錄'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('沒有符合篩選的紀錄'), findsOneWidget);
    expect(find.text('還沒有紀錄'), findsNothing);
    await tester.tap(find.byKey(Keys.emptyAction('entries')));
    await tester.pumpAndSettle();
    expect(find.text('沒有符合篩選的紀錄'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  /// The demo book with [count] spendings of today, each of 600 from the
  /// bank written with 400 paid in it for 代墊朋友 (review 159's probe).
  Ledger shared({int count = 1}) {
    final ledger = demoLedger();
    final today = ledger.today;
    for (var i = 0; i < count; i++) {
      ledger.entryCommands.addAll([
        Entry(
          id: 'paid$i',
          date: today,
          type: EntryType.expense,
          amount: 600,
          account: 'bank',
          category: ledger.categories.forEntries(income: false).first.name,
          note: '聚餐$i',
          group: 'g$i',
        ),
        Entry(
          id: 'lent$i',
          date: today,
          type: EntryType.transfer,
          amount: 400,
          account: 'bank',
          to: 'lent',
          category: '',
          note: '幫朋友付$i',
          group: 'g$i',
        ),
      ]);
    }
    return ledger;
  }

  testWidgets('R159-1: narrowed to a person, the share paid for them in a '
      'spending is listed and the sums are what they came to owe', (
    tester,
  ) async {
    final ledger = shared();
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    expect(find.text('幫朋友付0'), findsNothing, reason: 'one row, by 聚餐0');
    expect(find.text('聚餐0'), findsOneWidget);
    await tester.tap(find.byTooltip('篩選'));
    await tester.pumpAndSettle();
    await go(tester, ['帳戶', '代墊朋友', '套用']);
    expect(find.text('沒有符合篩選的紀錄'), findsNothing);
    expect(find.text('幫朋友付0'), findsOneWidget);
    expect(find.text('聚餐0'), findsNothing);
    // The sums are the person's money in and out: 400 more owed.
    // The day's, and the filter's own.
    expect(find.text('流入 400'), findsNWidgets(2));
    expect(find.textContaining('流出'), findsNothing);
  });

  testWidgets('R159-2: deleting picked spendings written with shares tells '
      'how many rows went, not how many entries', (tester) async {
    final ledger = shared(count: 2);
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    // A row is the entry's, keyed by its id; once picking, as a screen
    // reader presses it.
    await tester.longPress(find.byKey(const ValueKey('paid0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.menu(RecordMenuWords.pickMany)));
    await tester.pumpAndSettle();
    await go(tester, ['聚餐1']);
    expect(find.textContaining('已選 2 筆'), findsOneWidget);
    await tester.tap(find.byKey(Keys.deletePicked));
    await tester.pumpAndSettle();
    expect(ledger.entries.byId('lent1'), isNull);
    expect(find.text('已刪除 2 筆'), findsOneWidget);
  });

  testWidgets('a row held down answers with a heavier tap than a choice '
      '(F74)', (tester) async {
    final played = Haptics.perform;
    addTearDown(() => Haptics.perform = played);
    await show(tester, 360, 1, height: 800, book: shared(count: 1));
    await go(tester, ['紀錄']);
    final felt = <HapticKind>[];
    Haptics.perform = felt.add;
    await tester.longPress(find.byKey(const ValueKey('paid0')));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.menu(RecordMenuWords.pickMany)), findsOneWidget);
    expect(felt, [HapticKind.heavy]);
  });

  test('a category\'s name alone finds its entries (R159-11)', () {
    final ledger = demoLedger();
    final spending = ledger.entries.all.firstWhere(
      (e) => e.type == EntryType.expense && e.category.isNotEmpty,
    );
    expect(ledger.searchService.search(spending.category), contains(spending));
  });

  testWidgets('a search or filter heads each day with the sum of the '
      'entries it lists, not the whole day\'s', (tester) async {
    final ledger = emptyBook();
    final day = DateTime.utc(2026, 10, 4);
    for (final (id, amount, note) in [
      ('coffee', 140, '咖啡'),
      ('lunch', 500, '午餐'),
    ]) {
      ledger.entryCommands.add(
        Entry(
          id: id,
          date: day,
          type: EntryType.expense,
          amount: amount,
          account: 'cash',
          category: '飲食',
          note: note,
        ),
      );
    }
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    expect(find.text('支出 640'), findsOneWidget);
    await go(tester, ['~搜尋紀錄']);
    await tester.enterText(find.byType(TextField), '咖啡');
    await tester.pump(searchPause);
    await tester.pumpAndSettle();
    expect(find.text('支出 640'), findsNothing);
    // The day's, and the search's own.
    expect(find.text('支出 140'), findsNWidgets(2));
  });

  testWidgets('the months reach the latest entry written ahead, and no '
      'further', (tester) async {
    final ledger = emptyBook();
    // The book's today is 2026-10-31; the rent is written for December.
    ledger.entryCommands.add(
      Entry(
        id: 'rent',
        date: DateTime.utc(2026, 12, 5),
        type: EntryType.expense,
        amount: 15000,
        account: 'cash',
        category: '飲食',
        note: '房租',
      ),
    );
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    await go(tester, ['>', '>']);
    expect(shownPeriod('2026 年 12 月'), findsOneWidget);
    expect(find.text('房租'), findsOneWidget);
    await go(tester, ['>']);
    expect(shownPeriod('2026 年 12 月'), findsOneWidget);
    expect(
      lastListedDay(ledger.entries, ledger.today),
      DateTime.utc(2026, 12, 5),
    );
  });

  testWidgets('the weeks before this one fold to a line; a tap opens one', (
    tester,
  ) async {
    await show(tester, 360, 1, height: 1400);
    await go(tester, ['紀錄']);
    // The demo book's today is Sunday 10/4: 10/1 – 10/3 is last week.
    expect(find.text('Spotify Premium'), findsNothing);
    await go(tester, ['10/1 – 10/3']);
    expect(find.text('Spotify Premium'), findsOneWidget);
    await go(tester, ['10/1 – 10/3']);
    expect(find.text('Spotify Premium'), findsNothing);
    // A search lists every match, whatever its week.
    await go(tester, ['~搜尋紀錄']);
    await tester.enterText(find.byType(TextField), 'Spotify');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Spotify Premium'), findsWidgets);
  });
}
