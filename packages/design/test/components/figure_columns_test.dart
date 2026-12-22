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

  testWidgets('the lines under a figure in order, each read as it is said, '
      'beside the others or under them', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final width in [480.0, 160.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: const FigureColumns([
                  FigureColumn(
                    label: '市值',
                    value: '1,200',
                    sub: '3 股',
                    lines: [
                      (text: '今天 +30', spoken: '今天 漲 30 元'),
                      (text: '甲', spoken: null),
                    ],
                  ),
                  FigureColumn(label: '損益', value: '+200'),
                ]),
              ),
            ),
          ),
        ),
      );
      final side = top(tester, '市值') == top(tester, '損益');
      expect(side, width == 480, reason: '$width');
      expect(top(tester, '1,200'), lessThan(top(tester, '3 股')));
      expect(top(tester, '3 股'), lessThan(top(tester, '今天 +30')));
      expect(top(tester, '今天 +30'), lessThan(top(tester, '甲')));
      expect(
        tester.getSemantics(find.text('市值')).label,
        allOf(contains('3 股'), contains('今天 漲 30 元'), isNot(contains('+30'))),
      );
    }
    semantics.dispose();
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
