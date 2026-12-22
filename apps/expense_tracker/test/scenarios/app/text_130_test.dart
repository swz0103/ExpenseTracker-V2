import 'package:expense_tracker/src/features/tags/ui/merchant_bars.dart';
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

  /// Whether a merchant's name and what a visit comes to share a line.
  Future<bool> onOneLine(WidgetTester tester, double text) async {
    await show(tester, 360, text, height: 1600);
    await go(tester, ['更多', '標籤與商家']);
    final bar = find.byType(MerchantBar).first;
    final name = tester.widget<MerchantBar>(bar).merchant.name;
    Finder within(Finder words) => find.descendant(of: bar, matching: words);
    final top = tester.getCenter(within(find.text(name))).dy;
    final each = tester.getCenter(within(find.textContaining('每次約'))).dy;
    return (top - each).abs() < 6;
  }

  testWidgets('常去的商家 is laid out at 130% as at 100%', (tester) async {
    expect(await onOneLine(tester, 1.0), isTrue);
    expect(await onOneLine(tester, 1.3), isTrue);
    expect(await onOneLine(tester, 1.5), isFalse);
  });
}
