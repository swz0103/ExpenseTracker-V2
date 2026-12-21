import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _show(
  WidgetTester tester, {
  String first = '1,200',
  double text = 1,
  VoidCallback? onTap,
}) => tester.pumpWidget(
  MaterialApp(
    theme: appTheme(),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(text)),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            child: FigureColumns([
              FigureColumn(label: '甲', value: first, spoken: '一千二百元'),
              FigureColumn(
                label: '乙',
                value: '30',
                sub: '9/21 起',
                hint: '記一筆',
                onTap: onTap,
              ),
              const FigureColumn(label: '丙', value: '4'),
            ]),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  double top(WidgetTester tester, String words) =>
      tester.getTopLeft(find.text(words)).dy;

  testWidgets('side by side while they fit', (tester) async {
    await _show(tester);
    expect(top(tester, '甲'), top(tester, '乙'));
    expect(top(tester, '乙'), top(tester, '丙'));
  });

  testWidgets('one under another when a figure is too long, or the text is '
      'large', (tester) async {
    await _show(tester, first: '1,234,567,890,123');
    expect(top(tester, '甲'), lessThan(top(tester, '乙')));
    await _show(tester, first: '123,456', text: 2);
    expect(top(tester, '甲'), lessThan(top(tester, '乙')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('read as one thing each, in words, a button when it opens '
      'something', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await _show(tester, onTap: () => taps++);
    expect(
      tester.getSemantics(find.text('甲')).label,
      allOf(contains('甲'), contains('一千二百元'), isNot(contains('1,200'))),
    );
    final button = tester.getSemantics(find.text('乙'));
    expect(button.flagsCollection.isButton, isTrue);
    expect(button.hint, '記一筆');
    await tester.tap(find.text('30'));
    expect(taps, 1);
    semantics.dispose();
  });
}
