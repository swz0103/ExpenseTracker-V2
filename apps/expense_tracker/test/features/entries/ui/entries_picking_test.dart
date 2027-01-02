import 'dart:ui' show SemanticsAction, Tristate;

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/search_box.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/record_menu_messages.dart';
import 'package:expense_tracker/src/core/widgets/entry_tile.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_page.dart';
import 'package:expense_tracker/src/features/entries/ui/pick_bar.dart';
import 'package:expense_tracker/src/features/overview/ui/overview.dart';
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

  /// The row of the entry [id].
  Finder row(String id) =>
      find.byWidgetPredicate((w) => w is EntryTile && w.entry.id == id);

  /// Picks the rows of [ids] on 紀錄, the first from its menu.
  Future<void> pick(WidgetTester tester, List<String> ids) async {
    await tester.longPress(row(ids.first));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.menu(RecordMenuWords.pickMany)));
    await tester.pumpAndSettle();
    for (final id in ids.skip(1)) {
      await tester.tap(row(id));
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
        final lowest = (rows.last.widget as EntryRow).entry.id;
        await pick(tester, [lowest]);
        expect(find.textContaining('已選 1 筆').hitTestable(), findsOneWidget);
        expect(find.byKey(Keys.deletePicked).hitTestable(), findsOneWidget);
        expect(find.text('改分類').hitTestable(), findsOneWidget);
        expect(
          row(lowest).hitTestable(),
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
      await pick(tester, ['e0']);
      // Twice: the first ends where the list was thought to, its lines far
      // down not built yet.
      for (var i = 0; i < 2; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -9000));
        await tester.pumpAndSettle();
      }
      await tester.tap(row('e39'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已選 2 筆'), findsOneWidget);
    });
  });

  testWidgets('the rows picked are marked, and said to be', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, 360, 1, height: 800, book: lunches(2));
    await go(tester, ['紀錄']);
    // On the row's own node, which a screen reader lands on.
    Tristate said(String id) {
      final node = tester.getSemantics(row(id));
      expect(node.label, contains('午餐'));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      return node.flagsCollection.isSelected;
    }

    Finder mark(String id) => find.descendant(
      of: row(id),
      matching: find.byWidgetPredicate(
        (w) => w is GlyphIcon && w.glyph == Glyph.check,
      ),
    );
    expect(said('e0'), Tristate.none);
    await pick(tester, ['e0']);
    expect(said('e0'), Tristate.isTrue);
    expect(said('e1'), Tristate.isFalse);
    expect(mark('e0'), findsOneWidget);
    expect(mark('e1'), findsNothing);
    await tester.tap(row('e1'));
    await tester.tap(row('e0'));
    await tester.pumpAndSettle();
    expect(said('e0'), Tristate.isFalse);
    expect(said('e1'), Tristate.isTrue);
    expect(mark('e0'), findsNothing);
    semantics.dispose();
  });

  testWidgets('back lets go of those picked, then closes the search, and '
      'only then leaves the page', (tester) async {
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await show(tester, 360, 1, height: 800, book: lunches(3));
    await go(tester, ['紀錄', '~搜尋紀錄']);
    await tester.enterText(find.byType(TextField), '午餐');
    await tester.pump(searchPause);
    await tester.pumpAndSettle();
    await pick(tester, ['e0', 'e1']);
    await back();
    expect(find.byType(PickBar), findsNothing);
    expect(find.byType(EntriesPage), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await back();
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(EntriesPage), findsOneWidget);
    await back();
    expect(find.byType(EntriesPage), findsNothing);
    // On the page left, back is the app's own again.
    await go(tester, ['帳戶']);
    await back();
    expect(find.byType(OverviewPage), findsOneWidget);
  });

  group('a change to those picked is told with 復原', () {
    testWidgets('改分類', (tester) async {
      final ledger = lunches(3);
      await show(tester, 360, 1, height: 800, book: ledger);
      await go(tester, ['紀錄']);
      await pick(tester, ['e0', 'e1']);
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
      await tester.longPress(row('e0'));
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
      await pick(tester, ['e0']);
      await go(tester, ['改分類', '飲食']);
      expect(find.text('已改分類 0 筆，其餘 1 筆不適用'), findsOneWidget);
      expect(undo, findsNothing);
    });
  });
}
