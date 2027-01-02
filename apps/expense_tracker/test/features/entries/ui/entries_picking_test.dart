import 'package:design/design_system.dart';
import 'package:design/search_box.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/record_menu_messages.dart';
import 'package:expense_tracker/src/core/widgets/entry_tile.dart';
import 'package:expense_tracker/src/features/entries/ui/pick_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';
import '../../../support/seeded_book.dart' show emptyBook;

/// Entries of 紀錄 picked together and changed at once.
void main() {
  /// A book with [count] spendings of 飲食 from cash, two a day back from
  /// its today, 2026-10-31: 午餐0 the newest.
  Ledger lunches(int count) {
    final ledger = emptyBook();
    ledger.entryCommands.addAll([
      for (var i = 0; i < count; i++)
        Entry(
          id: 'e$i',
          date: DateTime.utc(2026, 10, 31 - i ~/ 2),
          type: EntryType.expense,
          amount: 100 + i,
          account: 'cash',
          category: '飲食',
          note: '午餐$i',
        ),
    ]);
    return ledger;
  }

  /// Picks the rows [notes] of 紀錄, the first from its menu.
  Future<void> pick(WidgetTester tester, List<String> notes) async {
    await tester.longPress(find.text(notes.first));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.menu(RecordMenuWords.pickMany)));
    await tester.pumpAndSettle();
    for (final note in notes.skip(1)) {
      await tester.tap(find.text(note));
      await tester.pumpAndSettle();
    }
  }

  final undo = find.byKey(Keys.snack(Words.undo));

  group('the bar of what to do with them', () {
    for (final (text, name) in [(1.0, 'plain'), (2.0, 'twice as large')]) {
      testWidgets('is on the screen wherever the list stands, its words '
          '$name', (tester) async {
        final ledger = lunches(60);
        await show(tester, 360, text, height: 800, book: ledger);
        await go(tester, ['紀錄', '~搜尋紀錄']);
        await tester.enterText(find.byType(TextField), '午餐');
        await tester.pump(searchPause);
        await tester.pumpAndSettle();
        final list = find.byType(ListView).last;
        await tester.drag(list, const Offset(0, -1500));
        await tester.pumpAndSettle();
        // The lowest row in sight, which the bar takes the place of.
        final rows = find.byType(EntryRow).hitTestable().evaluate().toList();
        final row = (rows.last.widget as EntryRow).entry;
        await pick(tester, [row.note]);
        expect(find.textContaining('已選 1 筆').hitTestable(), findsOneWidget);
        expect(find.byKey(Keys.deletePicked).hitTestable(), findsOneWidget);
        expect(find.text('改分類').hitTestable(), findsOneWidget);
        expect(
          find.text(row.note).hitTestable(),
          findsOneWidget,
          reason: 'the row picked is still in sight',
        );
        // Further up and down, it stays.
        await tester.drag(list, const Offset(0, 700));
        await tester.pumpAndSettle();
        expect(find.byKey(Keys.deletePicked).hitTestable(), findsOneWidget);
        await tester.tap(find.byTooltip('取消'));
        await tester.pumpAndSettle();
        expect(find.byType(PickBar), findsNothing);
      });
    }

    testWidgets('the last row can be scrolled clear of it', (tester) async {
      await show(tester, 360, 1, height: 800, book: lunches(40));
      await go(tester, ['紀錄', '~搜尋紀錄']);
      await tester.enterText(find.byType(TextField), '午餐');
      await tester.pump(searchPause);
      await tester.pumpAndSettle();
      await pick(tester, ['午餐0']);
      // Twice: the first ends where the list was thought to, its lines far
      // down not built yet.
      for (var i = 0; i < 2; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -9000));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('午餐39'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已選 2 筆'), findsOneWidget);
    });
  });

  group('a change to those picked is told with 復原', () {
    testWidgets('改分類', (tester) async {
      final ledger = lunches(3);
      await show(tester, 360, 1, height: 800, book: ledger);
      await go(tester, ['紀錄']);
      await pick(tester, ['午餐0', '午餐1']);
      await go(tester, ['改分類', '交通']);
      expect(ledger.entries.byId('e0')!.category, '交通');
      expect(find.text('已改分類 2 筆'), findsOneWidget);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(
        [for (final e in ledger.entries.all) e.category],
        ['飲食', '飲食', '飲食'],
      );
    });

    testWidgets('改帳戶, from one record\'s menu too', (tester) async {
      final ledger = lunches(1);
      await show(tester, 360, 1, height: 800, book: ledger);
      await go(tester, ['紀錄']);
      await tester.longPress(find.text('午餐0'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Keys.menu(RecordMenuWords.changeAccount)));
      await tester.pumpAndSettle();
      await go(tester, ['銀行']);
      expect(ledger.entries.byId('e0')!.account, 'bank');
      expect(find.text('已改帳戶 1 筆'), findsOneWidget);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(ledger.entries.byId('e0')!.account, 'cash');
    });

    testWidgets('with nothing changed there is nothing to take back', (
      tester,
    ) async {
      final ledger = lunches(2);
      await show(tester, 360, 1, height: 800, book: ledger);
      await go(tester, ['紀錄']);
      await pick(tester, ['午餐0']);
      await go(tester, ['改分類', '飲食']);
      expect(find.text('已改分類 0 筆，其餘 1 筆不適用'), findsOneWidget);
      expect(undo, findsNothing);
    });
  });
}
