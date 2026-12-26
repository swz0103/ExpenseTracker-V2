import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => Shade.dark = false);

  testWidgets('it turns the two round, by its name for a screen reader', (
    tester,
  ) async {
    var turned = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SwapButton(onPressed: () => turned++)),
      ),
    );
    await tester.tap(find.byTooltip('對調'));
    expect(turned, 1);
    expect(
      tester.getSize(find.byType(IconButton)).shortestSide,
      greaterThanOrEqualTo(40),
    );
    GlyphIcon icon() => tester.widget(find.byType(GlyphIcon));
    expect(icon().glyph, Glyph.arrow);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SwapButton(onPressed: () {}, glyph: Glyph.transfer),
        ),
      ),
    );
    expect(icon().glyph, Glyph.transfer);
  });

  test('its mark reads on it, and it stands out from a card, light and '
      'dark', () {
    for (final dark in [false, true]) {
      Shade.dark = dark;
      expect(
        contrastOf(PressColors.overMark, PressColors.over),
        greaterThanOrEqualTo(4.5),
      );
      expect(PressColors.over, isNot(AppColors.surface));
    }
  });
}
