/// The app's own number keys: what each types, what they refuse, and that
/// the phone's keyboard stays away.
library;

import 'package:design/design_system.dart';
import 'package:design/number_pad.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> press(WidgetTester tester, String keys) async {
    for (final key in keys.split('')) {
      await tester.tap(find.byKey(Keys.pad(key)));
      await tester.pump();
    }
  }

  group('a key typed into a field', () {
    test('goes in where the caret is, over what is chosen', () {
      final field = TextEditingController(text: '1290')
        ..selection = const TextSelection.collapsed(offset: 2);
      PadTyping.press(field, '5');
      expect((field.text, field.selection.end), ('12590', 3));
      PadTyping.press(field, '⌫');
      expect((field.text, field.selection.end), ('1290', 2));
      field.selection = const TextSelection(baseOffset: 1, extentOffset: 3);
      PadTyping.press(field, '00');
      expect((field.text, field.selection.end), ('1000', 3));
      field.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
      PadTyping.press(field, '⌫');
      expect((field.text, field.selection.end), ('0', 0));
      // Nothing stands before the caret.
      PadTyping.press(field, '⌫');
      expect(field.text, '0');
      PadTyping.press(field, 'C');
      expect(field.text, '');
    });

    test('goes at the end of a field no caret was in yet', () {
      final field = TextEditingController(text: '12');
      PadTyping.press(field, '3');
      expect(field.text, '123');
    });

    test('is not typed where it would be no plain number', () {
      final field = TextEditingController();
      void type(String keys, TextInputFormatter to) {
        for (final key in keys.split('')) {
          PadTyping.press(field, key, formatters: [to]);
        }
      }

      type('12345.6', PlainNumberFormatter(whole: 3));
      expect(field.text, '123');
      field.clear();
      type('.1..2345', PlainNumberFormatter(whole: 2, decimals: 3));
      expect(field.text, '0.123');
      type('C1234.5', PlainNumberFormatter(whole: 2, decimals: 3));
      expect(field.text, '12.5');
    });
  });

  group('the number pad', () {
    late List<String?> answers;

    Future<void> open(
      WidgetTester tester, {
      String initial = '',
      bool decimal = false,
      Size size = const Size(360, 640),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      answers = [];
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => answers.add(
                  await showNumberPad(
                    context,
                    title: '股價',
                    body: '沒有收盤價時先用它',
                    hint: '0',
                    initial: initial,
                    decimal: decimal,
                    formatters: [
                      PlainNumberFormatter(whole: 4, decimals: decimal ? 2 : 0),
                    ],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('gives back what was typed, and the phone\'s keyboard stays '
        'away', (tester) async {
      await open(tester, decimal: true);
      await press(tester, '12.345');
      expect(find.text('12.34'), findsOneWidget);
      expect(
        tester.testTextInput.setClientArgs!['inputType'],
        containsPair('name', 'TextInputType.none'),
      );
      await tester.tap(find.byKey(Keys.pad(Words.done)));
      await tester.pumpAndSettle();
      expect(answers, ['12.34']);
    });

    testWidgets('has a point only for decimals', (tester) async {
      await open(tester);
      expect(find.byKey(Keys.pad('.')), findsNothing);
      await press(tester, '12');
      await tester.tap(find.byKey(Keys.pad('00')));
      await tester.pump();
      expect(find.text('1200'), findsOneWidget);
    });

    testWidgets('left with something typed, asks first; unchanged, leaves', (
      tester,
    ) async {
      await open(tester, initial: '12');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(answers, [null]);
      await open(tester, initial: '12');
      await press(tester, '3');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('要捨棄修改嗎？'), findsOneWidget);
    });

    testWidgets('fits a small phone with the largest text, each key 48 dp', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, decimal: true);
      expect(tester.takeException(), isNull);
      for (final key in ['7', '00', '0', '.', '⌫', 'C', Words.done]) {
        final size = tester.getSize(find.byKey(Keys.pad(key)));
        expect(size.shortestSide, greaterThanOrEqualTo(48), reason: key);
      }
      // Lying down it scrolls.
      await tester.pumpWidget(const SizedBox());
      await open(tester, size: const Size(640, 360));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(Keys.pad('0')));
      await press(tester, '0');
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '0',
      );
    });
  });

  testWidgets('a number\'s box says what it is, what it holds and what is '
      'wrong, as one button', (tester) async {
    final semantics = tester.ensureSemantics();
    var opened = 0;
    Future<void> show(String text, {String? error}) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: PadBox(
            label: '信用額度',
            text: text,
            hint: '額度',
            error: error,
            sum: true,
            onTap: () => opened++,
          ),
        ),
      ),
    );
    await show('');
    expect(find.bySemanticsLabel('信用額度 額度'), findsOneWidget);
    await show('80,000', error: '超過上限');
    expect(find.text('超過上限'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('信用額度 80,000 超過上限')),
      matchesSemantics(
        label: '信用額度 80,000 超過上限',
        isButton: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.byType(PadBox));
    expect(opened, 1);
    expect(
      tester.getSize(find.byType(PadBox)).height,
      greaterThanOrEqualTo(48),
    );
    semantics.dispose();
  });
}
