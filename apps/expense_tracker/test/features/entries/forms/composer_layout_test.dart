/// Checks how the entry form stands on its sheet: the amount stays under
/// the tabs while the fields scroll below it, and with large words has a
/// line of its own to grow on.
library;

import 'package:design/glyphs.dart';
import 'package:expense_tracker/src/core/messages/compose_messages.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart'
    show AmountHero;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  Finder glyph(Glyph glyph) => find.descendant(
    of: find.byType(AmountHero),
    matching: find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == glyph),
  );

  testWidgets('the fields scroll under the amount, which stays', (
    tester,
  ) async {
    await show(tester, 360, 1, height: 620, book: demoLedger());
    await go(tester, ['~記一筆']);
    final before = tester.getRect(find.byType(AmountHero));
    final name = tester.getRect(find.text('飲食日常').last);
    await tester.dragFrom(name.center, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AmountHero)), before);
    expect(tester.getRect(find.text('飲食日常').last).top, lessThan(name.top));
  });

  testWidgets('the amount stands between its day and the calculator, and '
      'under them with large words', (tester) async {
    double? standard;
    for (final text in [1.0, 2.0]) {
      await show(tester, 360, text, height: 780, book: demoLedger());
      await go(tester, ['~記一筆']);
      final zero = tester.getRect(
        find.descendant(of: find.byType(AmountHero), matching: find.text('0')),
      );
      final day = tester.getRect(glyph(Glyph.calendar));
      final keys = tester.getRect(glyph(Glyph.calculator));
      if (standard case final standard?) {
        expect(zero.top, greaterThan(day.bottom));
        expect(zero.top, greaterThan(keys.bottom));
        // It grows as the rest of the form does.
        expect(zero.height, greaterThan(standard * 1.4));
      } else {
        standard = zero.height;
        expect(zero.left, greaterThan(day.right));
        expect(zero.right, lessThan(keys.left));
      }
      await go(tester, ['~取消']);
    }
  });

  testWidgets('what is wrong stands above the buttons, whole, however far '
      'the fields scroll (A56, G17)', (tester) async {
    await show(tester, 360, 1, height: 620, book: demoLedger());
    await go(tester, ['~記一筆', SaveWords.expense]);
    final said = find.text('請輸入金額');
    expect(said, findsOneWidget);
    final words = tester.getRect(said);
    expect(
      words.top,
      greaterThan(tester.getRect(find.byType(AmountHero)).bottom),
    );
    expect(words.bottom, lessThan(620));
    // Seen: a finger there finds the words, nothing over them.
    expect(said.hitTestable(), findsOneWidget);
  });
}
