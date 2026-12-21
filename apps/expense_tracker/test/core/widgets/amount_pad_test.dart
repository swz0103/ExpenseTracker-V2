import 'package:design/design_system.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart'
    show AmountHero;
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart';

/// 記一筆's keypad under the form (2026-12-21): what it types is the
/// amount as it is typed, a sum worked out, and ✓ records it.
void main() {
  setUpAll(loadFonts);

  Future<void> press(WidgetTester tester, String keys) async {
    for (final key in keys.split(' ')) {
      await tester.tap(find.byKey(Keys.pad(key)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Finder inHero(String words) =>
      find.descendant(of: find.byType(AmountHero), matching: find.text(words));

  testWidgets('a sum typed shows over what it comes to, and ✓ records '
      'that', (tester) async {
    final ledger = demoLedger();
    final before = ledger.entries.length;
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['~記一筆']);
    await press(tester, '1 2 0 + 3 5');
    expect(inHero('−155'), findsOneWidget);
    expect(inHero('120+35'), findsOneWidget);
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    final made = ledger.entries.all.skip(before).single;
    expect((made.type, made.amount), (EntryType.expense, 155));
  });

  testWidgets('⌫ takes back a key, and all of them leaves the untouched '
      '0', (tester) async {
    await show(tester, 360, 1, height: 800);
    await go(tester, ['~記一筆']);
    await press(tester, '8 5 ⌫');
    expect(inHero('−8'), findsOneWidget);
    await press(tester, '⌫');
    expect(inHero('0'), findsOneWidget);
  });

  testWidgets('a trade\'s keys type into the boxed figure, the shares '
      'then the price once its card is tapped, with a point in place of 00; '
      'the boxed card tapped again opens the calculator', (tester) async {
    await show(tester, 360, 1, height: 800);
    await go(tester, ['~記一筆', '^投資']);
    expect(find.byKey(Keys.pad('.')), findsOneWidget);
    expect(find.byKey(Keys.pad('00')), findsNothing);
    for (final key in ['2', '0', '0']) {
      await tester.tap(find.byKey(Keys.pad(key)));
      await tester.pump();
    }
    await go(tester, ['成交價']);
    for (final key in ['5', '0', '.', '5']) {
      await tester.tap(find.byKey(Keys.pad(key)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('200'), findsOneWidget);
    expect(find.text('50.5'), findsOneWidget);
    expect(find.byKey(Keys.calc('C')), findsNothing);
    await go(tester, ['成交價']);
    expect(find.byKey(Keys.calc('C')), findsOneWidget);
  });
}
