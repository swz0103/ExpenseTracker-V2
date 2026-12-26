import 'package:core/constants/category_colors.dart';
import 'package:design/components.dart';
import 'package:design/controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('each colour to choose is read by a name of its own', (
    tester,
  ) async {
    await show(
      tester,
      Wrap(
        children: [
          for (final (i, color) in categoryColorValues.indexed)
            SwatchButton(color: Color(color), selected: i == 0, onTap: () {}),
          SwatchButton(
            color: const Color(0xFF123456),
            selected: false,
            onTap: () {},
          ),
        ],
      ),
    );
    for (final name in categoryColorNames) {
      expect(find.bySemanticsLabel(name), findsOneWidget, reason: name);
    }
    expect(find.bySemanticsLabel('其他顏色'), findsOneWidget);
  });

  testWidgets('a filter is read as what a tap on it clears', (tester) async {
    var off = 0;
    await show(
      tester,
      ChoicePill.removable(label: '日常銀行', onRemove: () => off++),
    );
    await tester.tap(find.bySemanticsLabel('清除篩選：日常銀行'));
    expect(off, 1);
  });
}
