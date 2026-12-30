import 'package:design/components.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'accessibility_checks.dart';
import 'ink_contrast.dart';
import 'layout_checks.dart';
import 'places.dart';

/// The layout check's own rules, tried on words made to break them:
/// words cut short, as 「飲…」 for 飲食日常 was and passed,
/// and clipped without an ellipsis, as 12,500 cut to 12,5 in a narrow
/// share; a figure broken across lines, as 7,660 on
/// four lines was and passed, its glyph boxes overlapping from line to
/// line in the app's fonts.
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

  group('what is too small to tap', () {
    Future<List<String>> small(WidgetTester tester, List<Widget> rows) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Material(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: Space.s8),
              children: rows,
            ),
          ),
        ),
      );
      final found = smallTargets(tester);
      semantics.dispose();
      return found;
    }

    Widget cell(String name, {double? width, double height = 48}) => InkWell(
      onTap: () {},
      child: SizedBox(width: width, height: height, child: Text(name)),
    );

    testWidgets('a row as wide as its list counts, though Flutter\'s own '
        'check leaves out what touches an edge', (tester) async {
      expect(await small(tester, [cell('太矮', height: 43)]), [
        '「太矮」 (800.0 × 43.0)',
      ]);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('48 dp does not', (tester) async {
      expect(await small(tester, [cell('剛好')]), isEmpty);
    });

    Widget week(List<String> names, double width, {double height = 48}) => Row(
      children: [
        for (final name in names) cell(name, width: width, height: height),
      ],
    );

    testWidgets('a day of a week seven across may be narrower, not lower, and '
        'nothing else may', (tester) async {
      const days = ['日', '一', '二', '三', '四', '五', '六'];
      expect(await small(tester, [week(days, 40)]), isEmpty);
      expect(await small(tester, [week(days, 40, height: 44)]), hasLength(7));
      expect(await small(tester, [week(days, 20)]), hasLength(7));
      expect(
        await small(tester, [
          week(['現金', '銀行', '支付', '信用', '證券', '貸款', '更多'], 40),
        ]),
        hasLength(7),
      );
    });
  });

  group('words too faint to read', () {
    Future<List<String>> faint(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Material(
            color: AppColors.paper,
            child: Center(child: child),
          ),
        ),
      );
      // A button fades from one look to the next.
      await tester.pumpAndSettle();
      return faintWords(tester);
    }

    const grey = TextStyle(color: AppColors.faint);

    testWidgets('one line of a card read out as a whole counts', (
      tester,
    ) async {
      final found = await faint(
        tester,
        MergeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text('餘額 12,500'),
              Text('看不清楚', style: grey),
            ],
          ),
        ),
      );
      expect(found, hasLength(1));
      expect(found.single, contains('看不清楚'));
    });

    testWidgets('so do the words of a button that cannot be pressed', (
      tester,
    ) async {
      final found = await faint(
        tester,
        FilledButton(
          onPressed: null,
          style: FilledButton.styleFrom(
            disabledForegroundColor: AppColors.faint,
            disabledBackgroundColor: AppColors.surface,
          ),
          child: const Text('儲存'),
        ),
      );
      expect(found, hasLength(1));
      expect(
        await faint(
          tester,
          FilledButton(
            onPressed: null,
            style: solidButton(AppColors.accent),
            child: const Text('儲存'),
          ),
        ),
        isEmpty,
      );
    });
  });
}
