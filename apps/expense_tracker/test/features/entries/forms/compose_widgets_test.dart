import 'package:expense_tracker/src/core/design_system/theme.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Quiet words that say something are drawn in hint, which reads at
/// 4.5:1; faint is left for the 0 that waits to be typed (review 41 #4).
void main() {
  Color colourOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!.color!;

  Future<void> showHero(WidgetTester tester, {required bool empty}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AmountHero(
              label: '金額',
              unit: r'NT$',
              value: empty ? '0' : '200',
              color: AppColors.negative,
              onTap: () {},
              empty: empty,
            ),
          ),
        ),
      );

  testWidgets('the unit beside a typed amount is in hint', (tester) async {
    await showHero(tester, empty: false);
    expect(colourOf(tester, r'NT$'), AppColors.hint);
  });

  testWidgets('the unit beside the empty 0 waits in faint with it', (
    tester,
  ) async {
    await showHero(tester, empty: true);
    expect(colourOf(tester, r'NT$'), AppColors.faint);
    expect(colourOf(tester, '0'), AppColors.faint);
  });
}
