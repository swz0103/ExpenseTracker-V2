import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    bool after = false,
    double text = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Scaffold(
          body: Center(
            child: MarkedWords(
              Glyph.check,
              '已備份',
              style: const TextStyle(fontSize: 12, color: Colors.teal),
              after: after,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('a mark stands before its words, or after them', (tester) async {
    await show(tester);
    expect(
      tester.getRect(find.byType(GlyphIcon)).right,
      lessThan(tester.getRect(find.text('已備份')).left),
    );
    await show(tester, after: true);
    expect(
      tester.getRect(find.byType(GlyphIcon)).left,
      greaterThan(tester.getRect(find.text('已備份')).right),
    );
  });

  testWidgets('the mark is in the colour of its words, and as tall as they '
      'are at any text size', (tester) async {
    for (final text in [1.0, 2.0]) {
      await show(tester, text: text);
      final mark = tester.widget<GlyphIcon>(find.byType(GlyphIcon));
      expect(mark.color, Colors.teal);
      expect(tester.getSize(find.byType(GlyphIcon)).height, 12 * text);
    }
  });

  testWidgets('a switch off is an empty ring: its tick shows only while it '
      'is on (A56, G37)', (tester) async {
    for (final on in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TickSwitch(value: on, onChanged: (_) {}, label: '提醒'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GlyphIcon), on ? findsOneWidget : findsNothing);
      final box = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer),
      );
      final look = box.decoration! as BoxDecoration;
      expect(look.color, on ? isNotNull : isNull);
      expect(look.border, on ? isNull : isNotNull);
    }
  });
}
