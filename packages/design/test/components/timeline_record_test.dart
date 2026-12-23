import 'package:design/components.dart';
import 'package:design/display/amount_text.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget row({VoidCallback? onTap}) => MaterialApp(
    home: Scaffold(
      body: TimelineRecord(
        glyph: Glyph.food,
        color: Palette.orange,
        title: '早餐',
        detail: '現金',
        amount: AmountText.of(180, sense: AmountSense.spending),
        onTap: onTap,
        above: true,
        below: true,
      ),
    ),
  );

  testWidgets('a row is read in one go: title, detail and the amount', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(row(onTap: () {}));
    final node = tester.getSemantics(find.byType(TimelineRecord));
    expect(node.label, '早餐\n現金\n支出 180 元');
    expect(find.text('−180'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a row is tall enough to tap, and a tap reaches it', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(row(onTap: () => taps++));
    expect(
      tester.getSize(find.byType(TimelineRecord)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(find.text('早餐'));
    expect(taps, 1);
  });

  testWidgets('a point on the line has its dot under the icons and its '
      'words beside', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const TimelinePoint('今天 10/4', below: true),
              TimelineRecord(
                glyph: Glyph.food,
                color: Palette.orange,
                title: '早餐',
                amount: const Text('180'),
                onTap: () {},
                above: true,
              ),
            ],
          ),
        ),
      ),
    );
    final dot = find.descendant(
      of: find.byType(TimelinePoint),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            (w.decoration as BoxDecoration?)?.shape == BoxShape.circle,
      ),
    );
    expect(
      tester.getCenter(dot).dx,
      tester.getCenter(find.byType(GlyphIcon)).dx,
    );
    expect(
      tester.getTopLeft(find.text('今天 10/4')).dx,
      lessThan(tester.getTopLeft(find.text('早餐')).dx + 48),
    );
  });

  testWidgets('buttons under the words are pressed and read on their own, '
      'beside the row', (tester) async {
    final semantics = tester.ensureSemantics();
    final pressed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimelineRecord(
            glyph: Glyph.food,
            color: Palette.orange,
            title: '房租',
            amount: const Text('300'),
            tint: 0.28,
            onTap: () => pressed.add('row'),
            actions: TextButton(
              onPressed: () => pressed.add('button'),
              child: const Text('入帳'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('入帳'));
    await tester.tap(find.text('房租'));
    expect(pressed, ['button', 'row']);
    expect(find.bySemanticsLabel('入帳'), findsOneWidget);
    expect(find.bySemanticsLabel('房租\n300'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('入帳')).dy,
      greaterThan(tester.getBottomLeft(find.text('房租')).dy),
    );
    semantics.dispose();
  });

  testWidgets('at twice the text size the words still fit', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: row(),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
