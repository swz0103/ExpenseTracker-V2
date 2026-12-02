// Review round 15 (DAY-01): the day cells of the week strip and of the
// recurring calendar are seven across, so on a phone narrower than about
// 376 dp each is narrower than Android's 48 dp. D107 keeps them seven
// across, not scrolled sideways: a week seen at once matters more. They
// still meet WCAG 2.2's least target (24 by 24) on the narrowest phone.
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// WCAG 2.2's least size of a target (2.5.8), the floor D107 keeps.
const wcagLeastTarget = MinimumTapTargetGuideline(
  size: Size(24, 24),
  link: 'https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum',
);

void main() {
  setUpAll(loadFonts);

  for (final (name, taps) in const [
    ('the week strip of 總覽', <String>[]),
    ('the recurring calendar', ['更多', '定期交易']),
  ]) {
    for (final width in [320.0, 360.0]) {
      testWidgets('DAY-01 (D107): $name has day cells of at least 24 dp at '
          '${width.toInt()} dp', (tester) async {
        final semantics = tester.ensureSemantics();
        await show(tester, width, 1, height: 2600);
        await go(tester, taps);
        await expectLater(tester, meetsGuideline(wcagLeastTarget));
        semantics.dispose();
      });
    }
  }
}
