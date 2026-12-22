import 'package:expense_tracker/src/features/tags/ui/merchant_bars.dart';
import 'package:expense_tracker/src/features/tags/ui/tag_page.dart';
import 'package:expense_tracker/src/features/tags/ui/tags_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart';

void main() {
  setUpAll(loadFonts);

  Finder bars() => find.byType(MerchantBar, skipOffstage: false);

  double offset(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(TagsPage),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position
      .pixels;

  testWidgets('back from a merchant returns to 標籤與商家 as it was left: '
      'every merchant, by spending, as far down', (tester) async {
    await show(tester, 390, 1, height: 800);
    await go(tester, ['更多', '標籤與商家']);
    await go(tester, ['金額', '看全部']);
    await tester.drag(find.byType(TagsPage), const Offset(0, -300));
    await tester.pumpAndSettle();
    final left = offset(tester);
    expect(left, greaterThan(0));
    await go(tester, ['Apple']);
    expect(find.byType(TagPage), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(offset(tester), left);
    expect(
      find.descendant(of: bars(), matching: find.text('Apple')),
      findsOneWidget,
    );
    expect(tester.widget<MerchantBar>(bars().first).by.name, 'spending');
    // From 更多 again it opens at its top, the first few by visits.
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await go(tester, ['標籤與商家']);
    expect(offset(tester), 0);
    await tester.scrollUntilVisible(find.textContaining('看全部'), 200);
    expect(tester.widget<MerchantBar>(bars().first).by.name, 'visits');
  });

  testWidgets('back from a tag of a past year returns to that year', (
    tester,
  ) async {
    await show(tester, 390, 1);
    await go(tester, ['更多', '標籤與商家', '看 2025 年的標籤', '#日本旅遊']);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('#日本旅遊'), findsOneWidget);
  });

  testWidgets('back from a merchant found returns to what was found', (
    tester,
  ) async {
    await show(tester, 390, 1);
    await go(tester, ['更多', '標籤與商家', '~搜尋標籤和商家']);
    await tester.enterText(find.byType(TextField), '家');
    await tester.pumpAndSettle();
    await go(tester, ['家樂福']);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '家'), findsOneWidget);
    expect(bars(), findsOneWidget);
    // The keyboard stays down over the results.
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
