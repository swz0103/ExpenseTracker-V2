import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/recurring/forms/recurring_form_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';
import '../../../support/seeded_book.dart' show emptyBook;

/// D117: the recurring editor asks 要捨棄修改嗎？ only when a value differs
/// from the one it opened with, not because something was opened or
/// chosen and taken back.
void main() {
  // Today 2026-10-31: 健身房 falls due on the 2nd of every month.
  Ledger gym() => emptyBook(
    recurring: [
      const Recurring(
        id: 'gym',
        name: '健身房',
        amount: 800,
        day: 2,
        account: 'bank',
        category: '娛樂',
      ),
    ],
  );

  bool asked() => find.text('要捨棄修改嗎？').evaluate().isNotEmpty;

  Finder nameField() => find.byWidgetPredicate(
    (w) => w is EditableText && w.controller.text.startsWith('健身房'),
  );

  testWidgets('the 重複 sheet opened and closed as it was leaves on 取消 '
      'without asking', (tester) async {
    await show(tester, 360, 1, book: gym());
    await go(tester, ['更多', '定期交易', '全部項目', '健身房', '^每月 2 日']);
    // Back closes the 重複 sheet, nothing chosen.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(nameField(), findsOneWidget);
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(asked(), isFalse);
    expect(nameField(), findsNothing);
  });

  testWidgets('a name typed and typed back is no change; one left changed '
      'asks', (tester) async {
    await show(tester, 360, 1, book: gym());
    await go(tester, ['更多', '定期交易', '全部項目', '健身房']);
    await tester.enterText(nameField(), '健身房月費');
    await tester.pumpAndSettle();
    await tester.enterText(nameField(), '健身房');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(asked(), isFalse);

    await go(tester, ['健身房']);
    await tester.enterText(nameField(), '健身房月費');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(asked(), isTrue);
  });

  testWidgets('刪除 takes the item away at once, with 復原 (D82)', (tester) async {
    final ledger = gym();
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '定期交易', '全部項目', '健身房', '~刪除']);
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(ledger.recurring.all, isEmpty);
    expect(find.text('已刪除「健身房」'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect([for (final r in ledger.recurring.all) r.id], ['gym']);
  });

  testWidgets('R43 8: the amount of a US\$ item is typed in US\$', (
    tester,
  ) async {
    final book = emptyBook(
      recurring: [
        const Recurring(
          id: 'net',
          name: '串流',
          amount: 1000,
          day: 2,
          account: 'usd',
          category: '娛樂',
        ),
      ],
    );
    await show(tester, 360, 1, book: book);
    await go(tester, ['更多', '定期交易', '全部項目', '串流']);
    await tester.tap(find.bySemanticsLabel(RegExp('^金額')));
    await tester.pumpAndSettle();
    for (final key in ['C', '5', '0', Words.done]) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
    // US\$50 typed: 5,000 cents, shown as 50.00, and kept as such.
    expect(find.textContaining('50.00', findRichText: true), findsOneWidget);
    await go(tester, ['儲存']);
    expect(
      [for (final r in book.recurring.all) (r.id, r.amount)],
      [('net', 5000)],
    );
  });

  testWidgets('review 146 MED-3: a US\$ item\'s amount is read as shown, '
      '15.00 US dollars, never its 1500 cents', (tester) async {
    final book = emptyBook(
      recurring: [
        const Recurring(
          id: 'net',
          name: '串流',
          amount: 1500,
          day: 2,
          account: 'usd',
          category: '娛樂',
        ),
      ],
    );
    await show(tester, 360, 1, book: book);
    await go(tester, ['更多', '定期交易', '全部項目', '串流']);
    expect(find.bySemanticsLabel('金額 美元 15.00'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('1500')), findsNothing);
  });

  testWidgets('the category chosen is as large as those beside it, the names '
      'on one line', (tester) async {
    await loadFonts();
    await allPlaces
        .firstWhere((p) => p.name == '編輯定期交易')
        .open(tester, const Look(360, 1));
    final choices = find.byType(CategoryChoice);
    final names = {
      for (final choice in tester.widgetList<CategoryChoice>(choices))
        choice.chosen: tester
            .getRect(
              find.descendant(
                of: find.byWidget(choice),
                matching: find.text(choice.category.name),
              ),
            )
            .top,
    };
    expect(names.keys, unorderedEquals([true, false]));
    expect(names[true], names[false]);
  });
}
