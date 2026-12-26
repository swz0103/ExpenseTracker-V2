import 'package:design/code_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A made-up code: ETR1 and fourteen groups.
final _code = ['ETR1', for (var i = 10; i < 24; i++) '${i}A$i'.substring(0, 4)];

void main() {
  test('a code is its letters and digits in capitals, in groups of four, '
      'five to a line', () {
    expect(CodeGroups.lettersOf(' etr1-7kq4 m2'), 'ETR17KQ4M2');
    expect(CodeGroups.grouped('ETR17KQ4M2'), 'ETR1 7KQ4 M2');
    expect(CodeGroups.grouped('ETR1' * 6), 'ETR1 ETR1 ETR1 ETR1 ETR1\nETR1');
    expect(CodeGroups.missing(''), 15);
    expect(CodeGroups.missing('ETR1 7KQ4 M2'), 13);
    expect(CodeGroups.missing(_code.join()), 0);
    expect(CodeGroups.holds('etr1 7'), isTrue);
    expect(CodeGroups.holds('correct horse'), isFalse);
  });

  group('while typed', () {
    TextEditingValue typed(
      String before,
      String after, {
      int? at,
      bool only = true,
    }) => CodeFormatter(only: only).formatEditUpdate(
      TextEditingValue(text: before),
      TextEditingValue(
        text: after,
        selection: TextSelection.collapsed(offset: at ?? after.length),
      ),
    );

    test('the fifth letter starts the next group', () {
      final value = typed('ETR1', 'ETR17');
      expect(value.text, 'ETR1 7');
      expect(value.selection.end, 6);
    });

    test('a space taken away takes the letter before it', () {
      final value = typed('ETR1 7', 'ETR17', at: 4);
      expect(value.text, 'ETR7');
      expect(value.selection.end, 3);
    });

    test('a letter put right in the middle leaves the caret there', () {
      final value = typed('ETR1 7KQ4', 'ETR1 78KQ4', at: 7);
      expect(value.text, 'ETR1 78KQ 4');
      expect(value.selection.end, 7);
    });

    test('a pasted code keeps its sixty letters and no more', () {
      final value = typed('', '${_code.join('-')}-ZZZZ');
      expect(CodeGroups.lettersOf(value.text), _code.join());
      expect('\n'.allMatches(value.text), hasLength(2));
    });

    test('a password is left alone where one may be typed', () {
      expect(typed('', 'correct horse', only: false).text, 'correct horse');
      expect(typed('', 'etr17', only: false).text, 'ETR1 7');
    });
  });

  Future<TextEditingController> field(
    WidgetTester tester, {
    bool password = false,
    double width = 312,
    TextScaler scaler = TextScaler.noScaling,
  }) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: MediaQuery(
                data: MediaQueryData(textScaler: scaler),
                child: CodeField(
                  controller: controller,
                  label: '救援碼',
                  password: password,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('says how many groups are missing, and 貼上 puts the whole '
      'code in', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? {'text': '${_code.join('-')}\n'}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final controller = await field(tester);
    expect(find.text('還差 15 組'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'etr17kq4');
    await tester.pump();
    expect(controller.text, 'ETR1 7KQ4');
    expect(find.text('還差 13 組'), findsOneWidget);
    await tester.tap(find.text('貼上'));
    await tester.pumpAndSettle();
    expect(CodeGroups.lettersOf(controller.text), _code.join());
    expect(find.text('都齊了'), findsOneWidget);
  });

  testWidgets('a whole code takes three lines, also on a small phone with '
      'the text doubled', (tester) async {
    for (final (width, scaler) in [
      (312.0, TextScaler.noScaling),
      (240.0, const TextScaler.linear(2)),
    ]) {
      final controller = await field(tester, width: width, scaler: scaler);
      final empty = tester.getSize(find.byType(TextField));
      controller.text = CodeGroups.grouped(_code.join());
      await tester.pump();
      expect(tester.getSize(find.byType(TextField)), empty, reason: '$width');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the code is shown until the eye hides it; its keyboard learns '
      'nothing', (tester) async {
    await field(tester);
    final typed = tester.widget<TextField>(find.byType(TextField));
    expect(typed.obscureText, isFalse);
    expect(typed.enableIMEPersonalizedLearning, isFalse);
    expect(typed.keyboardType, TextInputType.visiblePassword);
    await tester.tap(find.bySemanticsLabel('隱藏救援碼'));
    await tester.pump();
    expect(find.bySemanticsLabel('顯示救援碼'), findsOneWidget);
    // Drawn as dots over words of no colour.
    final hidden = tester.widget<TextField>(find.byType(TextField));
    expect(hidden.style!.color!.a, 0);
  });

  testWidgets('a backup password typed there stays hidden, on one line, and '
      'a code falls into its groups', (tester) async {
    final controller = await field(tester, password: true);
    bool obscured() =>
        tester.widget<TextField>(find.byType(TextField)).obscureText;
    await tester.enterText(find.byType(TextField), 'correct horse');
    await tester.pump();
    expect(controller.text, 'correct horse');
    expect(obscured(), isTrue);
    expect(find.textContaining('還差'), findsNothing);
    await tester.enterText(find.byType(TextField), 'etr1-7kq4');
    await tester.pump();
    expect(controller.text, 'ETR1 7KQ4');
    expect(obscured(), isFalse);
    expect(find.text('還差 13 組'), findsOneWidget);
  });
}
