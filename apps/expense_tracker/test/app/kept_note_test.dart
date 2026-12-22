import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:design/keys.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// A record kept from 記一筆 is told with 復原 and 再記一筆: 復原 takes
/// it away again, 再記一筆 opens another like it.
void main() {
  Future<void> keep(WidgetTester tester) async {
    await go(tester, ['~記一筆']);
    for (final key in ['4', '2']) {
      await tester.tap(find.byKey(Keys.pad(key)));
      await tester.pump();
    }
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
  }

  testWidgets('復原 takes the new record away again', (tester) async {
    final ledger = demoLedger();
    final count = ledger.entries.length;
    await show(tester, 360, 1, book: ledger);
    await keep(tester);
    expect(ledger.entries.length, count + 1);
    expect(find.byKey(Keys.snack('再記一筆')), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.entries.length, count);
  });

  testWidgets('再記一筆 opens another like it', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, book: ledger);
    await keep(tester);
    await tester.tap(find.byKey(Keys.snack('再記一筆')));
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.pad('7')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('42')), findsWidgets);
  });
}
