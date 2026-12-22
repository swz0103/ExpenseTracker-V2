import 'package:design/theme.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Quiet words that say something are drawn in hint, which reads at
/// 4.5:1, the 0 that waits to be typed too (review 41 #4, review 55 #5).
void main() {
  Color colourOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!.color!;

  Future<void> showHero(
    WidgetTester tester, {
    required bool empty,
    Widget? lead,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AmountHero(
          label: '金額',
          unit: r'NT$',
          value: empty ? '0' : '200',
          color: AppColors.negative,
          onTap: () {},
          empty: empty,
          lead: lead,
        ),
      ),
    ),
  );

  testWidgets('the day before the amount is level with it', (tester) async {
    await showHero(tester, empty: false, lead: const Text('今天'));
    expect(
      tester.getCenter(find.text('今天')).dy,
      moreOrLessEquals(tester.getCenter(find.text('200')).dy, epsilon: 3),
    );
  });

  testWidgets('the unit beside a typed amount is in hint', (tester) async {
    await showHero(tester, empty: false);
    expect(colourOf(tester, r'NT$'), AppColors.hint);
  });

  testWidgets('the empty 0 and its unit wait in hint, not the kind colour', (
    tester,
  ) async {
    await showHero(tester, empty: true);
    expect(colourOf(tester, r'NT$'), AppColors.hint);
    expect(colourOf(tester, '0'), AppColors.hint);
  });
}
