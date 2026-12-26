import 'package:flutter/semantics.dart';

import 'dart:convert';

import 'package:design/dialogs.dart';
import 'package:design/keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// One clear pixel, as a PNG.
const _dot =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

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

  testWidgets('what a question is about stands under it as a list, with its '
      'note last', (tester) async {
    late Future<bool> answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => answer = confirm(
              context,
              '刪除舊備份？',
              '刪除',
              danger: true,
              facts: const [
                (label: '資料夾', value: '3 份', detail: '最新 10/2'),
                (label: '雲端', value: '1 份', detail: null),
              ],
              note: '新的備份不受影響',
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    double top(String words) => tester.getTopLeft(find.text(words)).dy;
    // The figure level with its name at the right end, the detail under
    // both; the note after the last of them.
    expect(top('3 份'), top('資料夾'));
    expect(
      tester.getTopRight(find.text('3 份')).dx,
      tester.getTopRight(find.text('1 份')).dx,
    );
    expect(top('最新 10/2'), greaterThan(top('資料夾')));
    expect(top('雲端'), greaterThan(top('最新 10/2')));
    expect(top('新的備份不受影響'), greaterThan(top('雲端')));
    // All of it reads from the left, the title too.
    expect(
      tester.getTopLeft(find.text('刪除舊備份？')).dx,
      tester.getTopLeft(find.text('新的備份不受影響')).dx,
    );
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
  });

  testWidgets('a picture shown large says what it is, and a tap closes it '
      '(A56, F64)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showImage(
              context,
              MemoryImage(base64Decode(_dot)),
              label: '收據',
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    final picture = find.bySemanticsLabel('收據');
    expect(picture, findsWidgets);
    tester.semantics.tap(find.semantics.byAction(SemanticsAction.tap).last);
    await tester.pumpAndSettle();
    expect(picture, findsNothing);
  });
}
