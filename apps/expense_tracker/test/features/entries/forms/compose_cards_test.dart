import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart' show loadFonts;

/// A split's bar: each part as wide as its share but never out of sight,
/// however small or many (2026-12-25).
void main() {
  setUpAll(loadFonts);

  test('a small share stays as wide as the bar is high, the others give '
      'way', () {
    final widths = SplitBar.shareWidths([12500, 1250, 30], 300);
    expect(widths.reduce((a, b) => a + b), closeTo(300, 0.001));
    expect(widths, everyElement(greaterThanOrEqualTo(10)));
    expect(widths[0], greaterThan(widths[1]));
  });

  test('more parts than the bar has room for share it evenly', () {
    final widths = SplitBar.shareWidths(List.filled(60, 1), 300);
    expect(widths, everyElement(closeTo(5, 0.001)));
  });

  test('nothing shared out yet: all alike', () {
    expect(SplitBar.shareWidths([0, 0], 300), [150, 150]);
    expect(SplitBar.shareWidths([], 300), isEmpty);
  });

  testWidgets('every part shows, in its category\'s colour', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SplitBar(
            parts: [
              (Category('飲食日常', 'food', 0xFFE8A33D), 125000),
              (Category('交通', 'car', 0xFF6BA368), 125),
            ],
          ),
        ),
      ),
    );
    final parts = tester.renderObjectList<RenderBox>(
      find.descendant(
        of: find.byType(SplitBar),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(parts, hasLength(2));
    expect([for (final p in parts) p.size.height], [10, 10]);
    expect(parts.last.size.width, 10);
  });

  testWidgets('a card whose words already name it is read once, not '
      'named twice', (tester) async {
    final handle = tester.ensureSemantics();
    Future<void> card(String value) => tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: PickCard(
            icon: Glyph.coins,
            label: '手續費',
            value: value,
            onTap: () {},
          ),
        ),
      ),
    );
    await card('手續費 30');
    expect(find.bySemanticsLabel('手續費 30'), findsOneWidget);
    await card('30');
    expect(find.bySemanticsLabel('手續費：30'), findsOneWidget);
    handle.dispose();
  });
}
