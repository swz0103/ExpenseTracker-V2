// What the calculator shows is what it keeps. A sum that is not
// an amount says why, and 完成 waits instead of keeping another amount.
import 'package:design/keys.dart';
import 'package:design/theme.dart' show PressColors, appTheme;
import 'package:design/type.dart' show FigureScale;
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/widgets/calculator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

import '../../support/android_text_scale.dart';
import '../../support/places.dart' show loadFonts;

void main() {
  /// Opens the calculator on [initial] in [unit], presses [keys], then
  /// 完成; what it returned, and whether it is still open.
  Future<(int?, bool)> press(
    WidgetTester tester,
    List<String> keys, {
    int initial = 500,
    String unit = 'TWD',
    bool signed = false,
  }) async {
    int? kept;
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                kept = await showCalculator(
                  context,
                  title: '金額',
                  initial: initial,
                  color: Colors.red,
                  unit: unit,
                  signed: signed,
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final key in keys) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pump();
    }
    await tester.tap(find.byKey(Keys.calc(Words.done)));
    await tester.pumpAndSettle();
    return (kept, closed);
  }

  String? problem() {
    final found = find.byKey(Keys.calcProblem);
    return found.evaluate().isEmpty
        ? null
        : (found.evaluate().single.widget as Text).data;
  }

  /// Whether 完成 is greyed out: drawn in the plain key's colours and
  /// read as not enabled.
  bool doneGreyed(WidgetTester tester) {
    final key = find.byKey(Keys.calc(Words.done));
    final material = tester.widget<Material>(
      find.descendant(of: key, matching: find.byType(Material)).first,
    );
    final semantics = tester.widget<Semantics>(
      find.descendant(of: key, matching: find.byType(Semantics)).first,
    );
    final greyed = material.color == PressColors.pill;
    expect(semantics.properties.enabled, !greyed);
    return greyed;
  }

  testWidgets('5÷0 says so and does not clear the amount to 0', (tester) async {
    final (kept, closed) = await press(tester, ['C', '5', '÷', '0']);
    expect(closed, isFalse);
    expect(kept, isNull);
    expect(problem(), '不能除以 0');
    expect(doneGreyed(tester), isTrue);
  });

  testWidgets('12−20 shows −8 and is not kept as 0', (tester) async {
    final (kept, closed) = await press(tester, ['C', '1', '2', '−', '2', '0']);
    expect(closed, isFalse);
    expect(kept, isNull);
    expect(find.text('−8'), findsOneWidget);
    expect(problem(), '金額不能小於 0');
    expect(doneGreyed(tester), isTrue);
    // Taken back to an amount, 完成 is offered again.
    await tester.tap(find.byKey(Keys.calc('⌫')));
    await tester.pump();
    expect(problem(), isNull);
    expect(doneGreyed(tester), isFalse);
  });

  testWidgets('1,234,567,890 is shown as typed and not cut to 999,999,999', (
    tester,
  ) async {
    final (kept, closed) = await press(tester, [
      'C',
      ...'1234567890'.split(''),
    ]);
    expect(closed, isFalse);
    expect(kept, isNull);
    expect(find.text('1,234,567,890'), findsOneWidget);
    expect(problem(), '金額不能超過 999,999,999');
    expect(doneGreyed(tester), isTrue);
  });

  testWidgets('± takes an amount below zero, where one may be', (tester) async {
    final (kept, closed) = await press(tester, ['C', '±', '7'], signed: true);
    expect((kept, closed), (-7, true));
    // One that starts below zero starts as it is, and ± takes it back.
    await tester.pumpWidget(const SizedBox());
    final (same, _) = await press(tester, [], initial: -1250, signed: true);
    expect(same, -1250);
    await tester.pumpWidget(const SizedBox());
    final (back, _) = await press(tester, ['±'], initial: -1250, signed: true);
    expect(back, 1250);
    await tester.pumpWidget(const SizedBox());
    await press(tester, ['÷', '0']);
    expect(find.byKey(Keys.calc('±')), findsNothing);
  });

  testWidgets('an amount is kept as shown', (tester) async {
    // 7 / 2 = 3.5 -> 4, shown and kept alike.
    final (kept, closed) = await press(tester, ['C', '7', '÷', '2']);
    expect(closed, isTrue);
    expect(kept, 4);
  });

  testWidgets('US cents are kept exactly', (tester) async {
    // 0.1 + 0.2 = 0.30 US$ = 30 cents.
    final (kept, _) = await press(tester, [
      'C',
      '.',
      '1',
      '+',
      '.',
      '2',
    ], unit: 'USD');
    expect(kept, 30);
  });

  testWidgets('the initial amount is offered as typed', (tester) async {
    // 1250 US cents start as 12.50; 完成 keeps them.
    final (kept, _) = await press(tester, const [], initial: 1250, unit: 'USD');
    expect(kept, 1250);
  });

  testWidgets('F107: the keys are named for a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCalculator(
                context,
                title: '金額',
                initial: 0,
                color: Colors.red,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final label in ['減', '加', '乘以', '除以', '兩個零', '三個零', '清除', '刪除']) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    handle.dispose();
  });

  testWidgets('NT\$ is written NT\$ as 記一筆 writes it, never TWD', (
    tester,
  ) async {
    Future<void> open(String unit) async {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCalculator(
                  context,
                  title: '金額',
                  initial: 500,
                  color: Colors.red,
                  unit: unit,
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

    await open('TWD');
    expect(find.text(r'NT$'), findsOneWidget);
    expect(find.text('TWD'), findsNothing);
    await open('USD');
    expect(find.text('USD'), findsOneWidget);
  });

  testWidgets('AmountTap fits a nine-digit figure beside its mark on a '
      'small phone at 200%: it takes the unit and figure, not a widget '
      'that could overflow it', (tester) async {
    await loadFonts();
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: AndroidTextScaler200(),
        ),
        child: MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: AmountTap(
                label: '金額',
                onTap: () {},
                minor: 999999999,
                currency: 'TWD',
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    // Whole, the unit beside it or over it.
    expect(
      paragraph.text.toPlainText().replaceAll('\n', ' '),
      'NT\$ 999,999,999',
    );
    // Inside the room beside the mark, and not below six tenths.
    final drawn = paragraph.getTransformTo(null).entry(0, 0);
    expect(drawn, greaterThanOrEqualTo(FigureScale.least));
    expect(paragraph.size.width * drawn, lessThanOrEqualTo(320 - 32));
  });

  testWidgets('AmountTap reads its amount in words from its minor units '
      'and currency: 金額 美元 15.00 for 1500 US cents, never 1500', (
    tester,
  ) async {
    Widget tap(int minor, String currency) => MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: AmountTap(
          label: '金額',
          onTap: () {},
          minor: minor,
          currency: currency,
        ),
      ),
    );
    await tester.pumpWidget(tap(1500, 'USD'));
    expect(find.textContaining('15.00', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel('金額 美元 15.00'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('1500')), findsNothing);
    await tester.pumpWidget(tap(15000, 'TWD'));
    expect(find.bySemanticsLabel('金額 15,000 元'), findsOneWidget);
  });

  testWidgets('a keyboard types on it: figures, signs, ⌫ and Enter', (
    tester,
  ) async {
    int? kept;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => kept = await showCalculator(
                context,
                title: '金額',
                initial: 0,
                color: Colors.red,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final key in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit9,
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.numpadAdd,
      LogicalKeyboardKey.numpad7,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    expect(find.text('123+7'), findsOneWidget);
    // 123+7−200 is no amount: Enter keeps it no more than 完成 does.
    for (final key in [
      LogicalKeyboardKey.numpadSubtract,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.enter,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(kept, isNull);
    expect(problem(), '金額不能小於 0');
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(kept, 130);
  });
}
