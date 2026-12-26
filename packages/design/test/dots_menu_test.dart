import 'package:design/keys.dart';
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

  testWidgets('in a page\'s header it has no block behind it', (tester) async {
    Color? behind() => tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(DotsMenu),
            matching: find.byType(Container),
          ),
        )
        .map((c) => (c.decoration as BoxDecoration?)?.color)
        .nonNulls
        .firstOrNull;
    Future<void> show({required bool bare}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DotsMenu(bare: bare, [DotsItem(Glyph.edit, '編輯', () {})]),
        ),
      ),
    );
    await show(bare: false);
    expect(behind(), isNotNull);
    await show(bare: true);
    expect(behind(), isNull);
  });

  testWidgets('the menu opens where it is asked, and runs the item picked', (
    tester,
  ) async {
    var deleted = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('open'),
              onPressed: () => showDotsMenu(context, const Offset(200, 300), [
                DotsItem(Glyph.edit, '編輯', () {}),
                DotsItem(Glyph.trash, '刪除', () => deleted++, danger: true),
              ]),
              child: const Text('開'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.byKey(Keys.menu('編輯')));
    expect(top.dx, closeTo(200, 24));
    expect(top.dy, closeTo(300, 24));
    await tester.tap(find.byKey(Keys.menu('刪除')));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(find.byKey(Keys.menu('編輯')), findsNothing);
  });

  testWidgets('it is read by its name', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DotsMenu([DotsItem(Glyph.edit, '編輯', () {})])),
      ),
    );
    expect(find.bySemanticsLabel('更多選項'), findsOneWidget);
  });
}
