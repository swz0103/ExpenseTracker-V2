import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a sub-page is named by its title alone, or with what it is '
      'in small words under it', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final sub in [null, '2330 · 個股']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CenterHeader('台積電', sub: sub, onBack: () {}),
          ),
        ),
      );
      final title = tester.getRect(find.text('台積電'));
      // In the middle of the page either way; the title alone is a heading.
      expect(title.center.dx, closeTo(400, 0.6));
      expect(
        tester.getSemantics(find.text('台積電')).flagsCollection.isHeader,
        isTrue,
      );
      expect(find.byType(OneLine), findsNWidgets(sub == null ? 1 : 2));
      if (sub == null) continue;
      expect(
        tester.getRect(find.text(sub)).top,
        greaterThanOrEqualTo(title.bottom),
      );
      expect(
        tester.getSemantics(find.text(sub)).flagsCollection.isHeader,
        isFalse,
      );
    }
    semantics.dispose();
  });

  testWidgets('a title too long for the middle has the room up to the '
      'buttons, on one line in large text', (tester) async {
    Future<(Rect, Rect)> show(String title, {double width = 320}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  child: CenterHeader(
                    title,
                    onBack: () {},
                    actions: [
                      for (final glyph in [Glyph.eye, Glyph.download])
                        HeaderButton(
                          glyph: glyph,
                          label: '$glyph',
                          onTap: () {},
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final buttons = find.byType(HeaderButton);
      return (
        tester.getRect(find.byType(OneLine)),
        Rect.fromLTRB(
          tester.getRect(find.byTooltip('返回')).right,
          0,
          tester.getRect(buttons.first).left,
          800,
        ),
      );
    }

    final (short, room) = await show('首頁', width: 700);
    expect(short.center.dx, closeTo(400, 0.6));
    final (long, between) = await show('9 月回顧');
    expect(long.height, lessThan(short.height * 1.3));
    expect(long.left, greaterThanOrEqualTo(between.left));
    expect(long.right, lessThanOrEqualTo(between.right));
    expect(room.width, greaterThan(between.width));
  });

  group('a button of a title row', () {
    Future<void> show(WidgetTester tester, int count, {double text = 1}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(text)),
              child: Scaffold(
                body: Center(
                  child: HeaderButton(
                    glyph: Glyph.inbox,
                    label: '通知匣，$count 筆',
                    count: count,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('has a mark with how many wait, at most 99, and none for '
        'none', (tester) async {
      await show(tester, 0);
      expect(find.byType(Text), findsNothing);
      await show(tester, 7);
      expect(find.text('7'), findsOneWidget);
      await show(tester, 120);
      expect(find.text('99'), findsOneWidget);
    });

    testWidgets('is as large with the mark as without, in large text too', (
      tester,
    ) async {
      for (final text in [1.0, 2.0]) {
        await show(tester, 0, text: text);
        final plain = tester.getRect(find.byType(HeaderButton));
        final icon = tester.getRect(find.byType(GlyphIcon));
        await show(tester, 7, text: text);
        expect(tester.getRect(find.byType(HeaderButton)), plain);
        expect(tester.getRect(find.byType(GlyphIcon)), icon);
        final mark = tester.getRect(find.text('7'));
        expect(plain.contains(mark.topLeft), isTrue);
        expect(plain.contains(mark.bottomRight), isTrue);
      }
    });

    testWidgets('is read as its label alone', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, 7);
      expect(find.bySemanticsLabel('7'), findsNothing);
      expect(find.byTooltip('通知匣，7 筆'), findsOneWidget);
      semantics.dispose();
    });
  });
}
