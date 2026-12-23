import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart' show CaptureState;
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

  testWidgets('one from 通知匣 is done with there once kept, and 復原 has it '
      'wait there again, not in the trash', (tester) async {
    final ledger = previewLedger();
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['~通知匣，14 筆待處理', 'UBER *TRIP']);
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    final capture = ledger.captures.all.singleWhere((c) => c.amount == 268);
    expect(capture.state, CaptureState.booked);
    final entry = ledger.entries.byId(capture.entryId)!;
    expect((entry.amount, entry.account), (268, 'card'));
    expect(find.text('UBER *TRIP'), findsNothing);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.entries.byId(capture.entryId), isNull);
    expect(ledger.trash.all, isEmpty);
    expect(ledger.captures.waiting, hasLength(14));
    expect(find.text('UBER *TRIP'), findsOneWidget);
  });

  testWidgets('one from 通知匣 is changed as an entry of the book is, with '
      '略過 in place of 刪除, told with 復原', (tester) async {
    final ledger = previewLedger();
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['~通知匣，14 筆待處理', 'UBER *TRIP']);
    expect(find.text('編輯中'), findsOneWidget);
    expect(find.text('收入'), findsNothing);
    await go(tester, ['^略過']);
    expect(ledger.captures.waiting, hasLength(13));
    expect(ledger.drafts.of('expense'), isNull);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(ledger.captures.waiting, hasLength(14));
  });

  testWidgets('one no reader could read is written as a new entry, the '
      'keypad ready for its amount', (tester) async {
    await show(tester, 360, 1, book: previewLedger());
    await go(tester, ['~通知匣，14 筆待處理', '國泰世華通知']);
    expect(find.text('編輯中'), findsNothing);
    expect(find.text('收入'), findsOneWidget);
    expect(find.byKey(Keys.pad('7')), findsOneWidget);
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
