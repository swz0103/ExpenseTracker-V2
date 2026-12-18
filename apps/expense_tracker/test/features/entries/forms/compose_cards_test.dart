import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/layout_checks.dart';
import '../../../support/places.dart' show loadFonts;

/// A split's bar (review 128, MED-1): each part as wide as its share but
/// never narrower than a finger, and its figure shrunk or cut with an
/// ellipsis where there is no room, never clipped to 12,5 for 12,500;
/// with large text, a part to a row.
void main() {
  setUpAll(loadFonts);

  test('a small share is given a finger\'s width, the others less', () {
    final widths = AllocationBar.shareWidths([12500, 1250, 300], 300)!;
    expect(widths.reduce((a, b) => a + b), closeTo(300, 0.001));
    expect(widths, everyElement(greaterThanOrEqualTo(Space.target)));
    expect(widths[0], greaterThan(widths[1]));
  });

  test('more parts than fingers fit: none', () {
    expect(AllocationBar.shareWidths([1, 1, 1, 1, 1, 1, 1], 300), isNull);
  });

  Future<void> bar(WidgetTester tester, double text) async {
    tester.view.physicalSize = const Size(360, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(360, 600),
            textScaler: TextScaler.linear(text),
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: AllocationBar(
                parts: [
                  (Category('飲食日常', 'food', 0xFFE8A33D), 125000),
                  (Category('交通', 'car', 0xFF6BA368), 12500),
                ],
                onTap: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final text in [1.0, 1.3, 2.0]) {
    testWidgets('at ${(text * 100).round()}% no part\'s words are clipped', (
      tester,
    ) async {
      await bar(tester, text);
      expect(cutShort(tester).where((w) => w.contains('12,5')), isEmpty);
      for (final p in tester.renderObjectList<RenderParagraph>(
        find.byType(RichText),
      )) {
        expect(p.softWrap || p.overflow != TextOverflow.clip, isTrue);
      }
      expect(wrapped(tester, figuresOnly: true), isEmpty);
    });
  }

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
