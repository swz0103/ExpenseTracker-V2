import 'package:design/keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/calc/winning_numbers.dart';
import 'package:ledger_lottery/src/feature/numbers_editor.dart';

import '../support/screen.dart';

void main() {
  late List<WinningNumbers?> answers;

  Future<void> open(WidgetTester tester, [WinningNumbers? from]) async {
    answers = [];
    await onScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              answers.add(await typeNumbers(context, autumn, from)),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('only eight digits each are kept; one that is not says so', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('9–10 月中獎號碼'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '9760-6522999');
    expect(find.text('97606522'), findsOneWidget);
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(answers, isEmpty);
    expect(find.text('每個號碼都是 8 個數字'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsNWidgets(4));
    for (var i = 1; i < 5; i++) {
      await tester.enterText(find.byType(TextField).at(i), '1234567$i');
    }
    await tester.pump();
    expect(find.byIcon(Icons.error_outline), findsNothing);
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(answers, [
      WinningNumbers(
        special: '97606522',
        grand: '12345671',
        first: const ['12345672', '12345673', '12345674'],
        typed: true,
      ),
    ]);
  });

  testWidgets('the numbers are typed on the app\'s own keys, one field after '
      'the other', (tester) async {
    await open(tester);
    Future<void> press(String keys) async {
      for (final key in keys.split('')) {
        await tester.tap(find.byKey(Keys.pad(key)));
        await tester.pump();
      }
    }

    String text(int i) =>
        tester.widget<TextField>(find.byType(TextField).at(i)).controller!.text;

    // The eighth digit goes on to the next field; back in the first, what
    // is typed past it is left out.
    for (var i = 1; i <= 5; i++) {
      await press('1234567$i');
      await tester.pumpAndSettle();
    }
    await press('9');
    expect(
      [for (var i = 0; i < 5; i++) text(i)],
      [for (var i = 1; i <= 5; i++) '1234567$i'],
    );
    await tester.tap(find.byType(TextField).at(1));
    await tester.pumpAndSettle();
    await press('C');
    expect((text(0), text(1)), ('12345671', ''));
    await press('87654321');
    expect(text(1), '87654321');
    expect(
      tester.testTextInput.setClientArgs!['inputType'],
      containsPair('name', 'TextInputType.none'),
    );
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(answers.single!.grand, '87654321');
  });

  testWidgets('each number says which it is, once', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final scale in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      for (final (i, name) in ['特別獎', '特獎', '頭獎 1', '頭獎 2', '頭獎 3'].indexed) {
        final said = tester.getSemantics(find.byType(EditableText).at(i)).label;
        expect(name.allMatches(said), hasLength(1), reason: '$scale $said');
      }
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    }
    semantics.dispose();
  });

  testWidgets('starts from those there are, and asks before a change is '
      'given up', (tester) async {
    await open(tester, autumnNumbers);
    expect(find.text('28745017'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '1');
    await tester.pump();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('要捨棄修改嗎？'), findsOneWidget);
    await tester.tap(find.text('捨棄'));
    await tester.pumpAndSettle();
    expect(answers, [null]);
  });
}
