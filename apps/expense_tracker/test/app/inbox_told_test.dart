import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/inbox_told.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';

/// What the inbox did while the app was away, told once it is back.
void main() {
  final ledger = ledgerOf(today: day(2026, 12, 21));
  final lunch = entryOf(
    'again-1',
    day(2026, 12, 21),
    EntryType.expense,
    120,
    'bank',
    category: '飲食',
    merchant: '早餐店',
  );

  Future<void> told(
    WidgetTester tester,
    void Function(BuildContext context) tell,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const Key('go'),
              onPressed: () => tell(context),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('go')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  testWidgets('what was booked is told', (tester) async {
    await told(
      tester,
      (context) => tellInbox(context, ledger, (
        booked: 2,
        recorded: const [],
        takeBack: null,
        review: const [],
      )),
    );
    expect(find.textContaining('2 筆'), findsOneWidget);
    expect(find.text('復原'), findsNothing);
  });

  testWidgets('what was recorded again is named, and taken back', (
    tester,
  ) async {
    var undone = 0;
    await told(
      tester,
      (context) => tellInbox(context, ledger, (
        booked: 1,
        recorded: [lunch],
        takeBack: () => undone++,
        review: const [],
      )),
    );
    expect(find.textContaining('早餐店'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack(Words.undo)));
    expect(undone, 1);
  });

  testWidgets('what could not be booked is listed', (tester) async {
    await told(
      tester,
      (context) => tellInbox(context, ledger, (
        booked: 0,
        recorded: const [],
        takeBack: null,
        review: const ['房租沒有入帳', '網路沒有入帳'],
      )),
    );
    expect(find.text('房租沒有入帳\n網路沒有入帳'), findsOneWidget);
  });

  testWidgets('purchases booked by themselves are told with 復原', (
    tester,
  ) async {
    var undone = 0;
    await told(
      tester,
      (context) => tellSelfBooked(context, (count: 3, undo: () => undone++)),
    );
    expect(find.text('刷卡自動入帳 3 筆'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack(Words.undo)));
    expect(undone, 1);
  });
}
