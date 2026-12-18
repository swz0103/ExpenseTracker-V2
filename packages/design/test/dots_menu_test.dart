import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the ⋯ of a card is pressed anywhere in 48 dp, though it '
      'looks 40', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: DotsMenu([DotsItem(Glyph.edit, '編輯', () => opened++)]),
          ),
        ),
      ),
    );
    final button = tester.getSize(find.byType(DotsMenu));
    expect(button.width, greaterThanOrEqualTo(Space.target));
    expect(button.height, greaterThanOrEqualTo(Space.target));
    final ink = tester.getSize(
      find.descendant(
        of: find.byType(DotsMenu),
        matching: find.byType(InkWell),
      ),
    );
    expect(ink.width, greaterThanOrEqualTo(Space.target));
    expect(ink.height, greaterThanOrEqualTo(Space.target));
    // Pressed at its very corner, outside the 40 dp it shows, it opens.
    await tester.tapAt(
      tester.getTopLeft(find.byType(DotsMenu)) + const Offset(1, 1),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
