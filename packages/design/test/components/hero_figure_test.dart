import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page's main figure as a button: one tap target and one line to a
/// screen reader, what it opens at the far right.
void main() {
  Future<void> put(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 320, child: child),
        ),
      ),
    ),
  );

  testWidgets('with a tap, all of it is one button read out in words, its '
      'end at the right edge', (tester) async {
    var taps = 0;
    await put(
      tester,
      HeroFigure(
        icon: Glyph.wallet,
        label: 'worth',
        value: '1,200',
        end: const Text('open'),
        spoken: 'worth, 1,200 dollars',
        onTap: () => taps++,
      ),
    );
    expect(
      tester.getTopRight(find.text('open')).dx,
      moreOrLessEquals(320 - 16, epsilon: 0.5),
    );
    await tester.tap(find.byType(HeroFigure));
    expect(taps, 1);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.bySemanticsLabel('worth, 1,200 dollars')),
      matchesSemantics(
        label: 'worth, 1,200 dollars',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(find.bySemanticsLabel('1,200'), findsNothing);
    semantics.dispose();
  });

  testWidgets('without one it is a card to read, as before', (tester) async {
    await put(
      tester,
      const HeroFigure(icon: Glyph.wallet, label: 'worth', value: '1,200'),
    );
    expect(find.byType(InkWell), findsNothing);
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('1,200')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the key of a dashed line is two dashes', (tester) async {
    int marks() => find
        .descendant(
          of: find.byType(LegendKey),
          matching: find.byType(DecoratedBox),
        )
        .evaluate()
        .length;
    await put(tester, const LegendKey(Colors.black, 'goal', line: true));
    expect(marks(), 1);
    await put(tester, const LegendKey(Colors.black, 'goal', dashed: true));
    expect(marks(), 2);
  });
}
