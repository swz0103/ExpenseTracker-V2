import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'layout_checks.dart';
import 'places.dart';

/// The layout check's own rules, tried on words made to break them:
/// words cut short (A11Y-01), as 「飲…」 for 飲食日常 was and passed,
/// and clipped without an ellipsis, as 12,500 cut to 12,5 in a narrow
/// share (review 128, MED-1); a figure broken across lines, as 7,660 on
/// four lines was and passed, its glyph boxes overlapping from line to
/// line in the app's fonts (review 128, HIGH-2).
void main() {
  setUpAll(loadFonts);

  Future<void> lay(WidgetTester tester, Widget words, {double width = 40}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Material(
            child: Center(
              child: SizedBox(width: width, child: words),
            ),
          ),
        ),
      );

  const cut = Text('飲食日常', maxLines: 1, overflow: TextOverflow.ellipsis);

  testWidgets('a name cut with an ellipsis counts', (tester) async {
    await lay(tester, cut);
    expect(cutShort(tester), ['飲食日常']);
  });

  testWidgets('a name that fits does not', (tester) async {
    await lay(tester, const Text('飲', maxLines: 1));
    expect(cutShort(tester), isEmpty);
  });

  for (final overflow in [TextOverflow.clip, TextOverflow.fade]) {
    testWidgets('a figure clipped on a line that does not wrap counts '
        '(${overflow.name})', (tester) async {
      await lay(
        tester,
        Text('12,500', maxLines: 1, softWrap: false, overflow: overflow),
      );
      expect(cutShort(tester), ['12,500']);
    });
  }

  testWidgets('a figure that fits its unwrapped line does not', (tester) async {
    await lay(
      tester,
      const Text(
        '12',
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
      ),
      width: 200,
    );
    expect(cutShort(tester), isEmpty);
  });

  const big = TextStyle(fontSize: TextSize.body * 2);

  testWidgets('7,660 on four lines counts as wrapped', (tester) async {
    await lay(tester, const Text('7,660', style: big), width: 32);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText),
    );
    // As drawn on 桌面小工具 at 200%: a line for each piece.
    expect(
      linesOf(paragraph, const TextRange(start: 0, end: 5)),
      greaterThan(2),
    );
    expect(wrapped(tester, figuresOnly: true), ['7,660 in 7,660']);
    expect(wrapped(tester), contains('7,660'));
  });

  testWidgets('a figure inside a sentence, broken, counts', (tester) async {
    await lay(
      tester,
      const Text('原借 USD 400,000.00 尚欠', style: big),
      width: 120,
    );
    expect(
      wrapped(tester, figuresOnly: true),
      contains(startsWith('USD 400,000.00')),
    );
  });

  testWidgets('a figure on a line of its own, with words around it on '
      'others, does not', (tester) async {
    await lay(tester, const Text('原借\n400,000\n尚欠', style: big), width: 200);
    expect(wrapped(tester, figuresOnly: true), isEmpty);
  });

  testWidgets('a short word on one line in two fonts does not', (tester) async {
    await lay(tester, const Text('餘額 12'), width: 200);
    expect(wrapped(tester), isEmpty);
  });
}
