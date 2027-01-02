import 'package:design/design_system.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/record_menu_messages.dart';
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

  /// Opens 紀錄 and picks [notes] of its rows, the first from its menu.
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
