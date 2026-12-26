import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/ledger/services/name_uses.dart';
import 'package:expense_tracker/src/core/widgets/ask_uses.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A merge or a delete of a name says how many it changes and waits for a
/// yes (A56, G27); on nothing it goes ahead.
void main() {
  late List<bool> answers;
  setUp(() => answers = []);

  Future<void> ask(
    WidgetTester tester,
    Future<bool> Function(BuildContext context) how,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => answers.add(await how(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('a merge lists the entries and the recurring items', (
    tester,
  ) async {
    const NameUses uses = (entries: 43, recurring: 2);
    await ask(tester, (c) => askMerge(c, uses, from: '早餐', into: '飲食'));
    expect(find.text('把「早餐」合併到「飲食」？'), findsOneWidget);
    expect(find.text('43 筆'), findsOneWidget);
    expect(find.text('2 筆'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(answers, [true]);
  });

  testWidgets('a delete says the entries stay, and may be turned down', (
    tester,
  ) async {
    const NameUses uses = (entries: 43, recurring: 0);
    await ask(tester, (c) => askNameDeleted(c, uses, '早餐店'));
    expect(find.text('刪除「早餐店」？'), findsOneWidget);
    expect(find.text('紀錄會留著，只拿掉這個名稱'), findsOneWidget);
    expect(find.text('固定收支'), findsNothing);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    expect(answers, [false]);
  });

  testWidgets('on nothing, it is not asked', (tester) async {
    const NameUses none = (entries: 0, recurring: 0);
    await ask(tester, (c) => askNameDeleted(c, none, '早餐店'));
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(answers, [true]);
  });
}
