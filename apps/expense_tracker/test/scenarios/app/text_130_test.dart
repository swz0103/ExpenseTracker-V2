import 'package:design/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart';

/// At 130% the pages are laid out as at 100%, only with larger words:
/// A11Y-01's wider and taller blocks, for a name on more lines rather
/// than cut short, come with large text (150% and more), not before
/// (review 128). A block that grew at 130% moved the page under it, and
/// a row showed a card fewer.
void main() {
  setUpAll(loadFonts);

  /// The width of the first card of 總覽's day row.
  Future<double> dayCard(WidgetTester tester, double text) async {
    await show(tester, 360, text, height: 1600);
    await tester.pumpAndSettle();
    // A list at the standard sizes; with large text a row as tall as its
    // tallest card, for a title on more lines (review 140).
    final row = find.byWidgetPredicate(
      (w) => switch (w) {
        ListView(:final scrollDirection) ||
        SingleChildScrollView(
          :final scrollDirection,
        ) => scrollDirection == Axis.horizontal,
        _ => false,
      },
    );
    final card = find.descendant(of: row, matching: find.byType(ColorCard));
    return tester.getSize(card.first).width;
  }

  testWidgets('總覽\'s day cards are as wide at 130% as at 100%', (tester) async {
    final standard = await dayCard(tester, 1.0);
    expect(await dayCard(tester, 1.3), standard);
    expect(await dayCard(tester, 1.5), greaterThan(standard));
  });

  /// Whether the 商家 podium stands at its standard height.
  Future<bool> standardPodium(WidgetTester tester, double text) async {
    await show(tester, 360, text, height: 1600);
    await tester.pumpAndSettle();
    await go(tester, ['更多', '標籤與商家', '商家']);
    return find
        .byWidgetPredicate((w) => w is SizedBox && w.height == 220)
        .evaluate()
        .isNotEmpty;
  }

  testWidgets('the 商家 podium is as tall at 130% as at 100%', (tester) async {
    expect(await standardPodium(tester, 1.0), isTrue);
    expect(await standardPodium(tester, 1.3), isTrue);
    expect(await standardPodium(tester, 1.5), isFalse);
  });
}
