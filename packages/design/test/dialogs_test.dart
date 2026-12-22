import 'package:design/dialogs.dart';
import 'package:design/keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Confirmation level 3: a change to the whole book that cannot be taken
/// back waits for its word to be typed.
void main() {
  Future<Future<bool>> ask(WidgetTester tester) async {
    late Future<bool> answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => answer = confirmByTyping(
              context,
              '清空帳本？',
              '清空',
              body: '8,177 筆紀錄會全部刪除，上次備份是 10/2',
              word: '清空',
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return answer;
  }

  DialogChoice goAhead(WidgetTester tester) =>
      tester.widget<DialogChoice>(find.byKey(Keys.confirm));

  testWidgets('the red button waits for the word', (tester) async {
    final answer = await ask(tester);
    expect(find.text('8,177 筆紀錄會全部刪除，上次備份是 10/2'), findsOneWidget);
    expect(goAhead(tester).onTap, isNull);
    expect(goAhead(tester).tone, ChoiceTone.danger);
    await tester.enterText(find.byKey(Keys.askedText), '清');
    await tester.pump();
    expect(goAhead(tester).onTap, isNull);
    await tester.enterText(find.byKey(Keys.askedText), ' 清空 ');
    await tester.pump();
    expect(goAhead(tester).onTap, isNotNull);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
  });

  testWidgets('取消 answers no', (tester) async {
    final answer = await ask(tester);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });
}
