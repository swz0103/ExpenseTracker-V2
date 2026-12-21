import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/model/listed_days.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_page.dart'
    show searchPause;
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/src/core/messages/record_menu_messages.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';
import '../../../support/seeded_book.dart' show emptyBook;

/// 紀錄's search: what is typed is looked for after a pause in typing,
/// the balance above says what is searched for, and the search's ✕ takes
/// it away. (The time a search takes on a large book is the timing gate's,
/// test/perf/records_page_gate_test.dart.)
void main() {
  testWidgets('a search waits for a pause in typing, and its ✕ ends it', (
    tester,
  ) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    final field = find.byType(TextField).first;
    final clear = find.descendant(of: field, matching: find.byType(IconButton));
    expect(clear, findsNothing, reason: 'nothing typed, nothing to clear');

    await tester.enterText(field, '午');
    // Not yet: the search waits 250 ms after the last letter.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('搜尋「午」'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('搜尋「午」'), findsOneWidget);

    expect(clear, findsOneWidget);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.text('搜尋「午」'), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  testWidgets('the balance above the list is headed with its month '
      '(review 16: N 月結餘)', (tester) async {
    // The demo book's today is 2026-10-04.
    await show(tester, 360, 1, height: 800, book: demoLedger());
    await go(tester, ['紀錄']);
    expect(find.text('10 月結餘'), findsOneWidget);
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
    await tester.enterText(find.byType(TextField).first, '沒有這種東西');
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
    expect(find.textContaining('搜尋「'), findsNothing);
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
    expect(find.text('流入'), findsOneWidget);
    expect(find.text('流出'), findsOneWidget);
    expect(find.text('400'), findsWidgets);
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

  testWidgets('review 159 R159-11: the search box names every field the '
      'search looks in, the category too', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['紀錄']);
    final hint = tester
        .widget<TextField>(find.byType(TextField).first)
        .decoration!
        .hintText!;
    expect(hint, '搜尋備註、商家、分類、標籤、金額');
    // A category's name alone finds its entries.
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
    await tester.enterText(find.byType(TextField).first, '咖啡');
    await tester.pump(searchPause);
    await tester.pumpAndSettle();
    expect(find.text('支出 640'), findsNothing);
    expect(find.text('支出 140'), findsOneWidget);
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
    final next = find.byTooltip(Words.nextMonth);
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('2026 年 12 月'), findsOneWidget);
    expect(find.text('房租'), findsOneWidget);
    final arrow = find.ancestor(of: next, matching: find.byType(IconButton));
    expect(tester.widget<IconButton>(arrow.first).onPressed, isNull);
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
    await tester.enterText(find.byType(TextField).first, 'Spotify');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Spotify Premium'), findsWidgets);
  });
}
