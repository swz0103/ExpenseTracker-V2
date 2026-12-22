import 'package:design/display/shown.dart';
import 'package:expense_tracker/src/features/tags/model/merchant_ranks.dart';
import 'package:expense_tracker/src/features/tags/ui/merchant_bars.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const most = MerchantRank('早餐', 30, 1800);

  Future<void> pump(
    WidgetTester tester,
    MerchantRank merchant, {
    RankBy by = RankBy.visits,
    bool hidden = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MerchantBar(
          merchant,
          most: most,
          by: by,
          shown: Shown(hidden),
          onTap: () {},
        ),
      ),
    ),
  );

  double share(WidgetTester tester) => tester
      .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
      .widthFactor!;

  testWidgets('the initial, the bar and its figure follow what is measured', (
    tester,
  ) async {
    const books = MerchantRank('書店', 3, 900);
    await pump(tester, books);
    expect(find.text('書'), findsOneWidget);
    expect(find.text('3 次'), findsOneWidget);
    expect(find.text('每次約 300'), findsOneWidget);
    expect(share(tester), 0.1);
    await pump(tester, books, by: RankBy.spending);
    expect(find.text('900'), findsOneWidget);
    expect(share(tester), 0.5);
  });

  testWidgets('it is one button said in one sentence, 48 dp high', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const MerchantRank('書店', 3, 900));
    final bar = find.bySemanticsLabel('書店，去過 3 次，共花 900 元，每次約 300 元');
    expect(bar, findsOneWidget);
    expect(tester.getSize(bar).height, greaterThanOrEqualTo(48));
    await pump(tester, const MerchantRank('書店', 3, 900), hidden: true);
    expect(find.text('每次約 ••••'), findsOneWidget);
    expect(
      find.bySemanticsLabel('書店，去過 3 次，共花 金額已隱藏，每次約 金額已隱藏'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('one only planned has no bar and no average', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const MerchantRank('台電', 0, 0));
    expect(find.text('還沒去過'), findsOneWidget);
    expect(find.textContaining('每次約'), findsNothing);
    expect(share(tester), 0);
    expect(find.bySemanticsLabel('台電，還沒去過'), findsOneWidget);
    semantics.dispose();
  });
}
