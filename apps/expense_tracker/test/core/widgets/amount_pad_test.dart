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

  testWidgets('a trade has no keypad: its amount comes from its shares and '
      'price', (tester) async {
    await show(tester, 360, 1, height: 800);
    await go(tester, ['~記一筆']);
    expect(find.byKey(Keys.pad('7')), findsOneWidget);
    await go(tester, ['^投資']);
    expect(find.byKey(Keys.pad('7')), findsNothing);
  });
}
