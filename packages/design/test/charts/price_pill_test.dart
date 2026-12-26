import 'package:design/charts/price_pill.dart';
import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, PricePill pill) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: Center(child: pill)),
    ),
  );
  TextStyle styleOf(WidgetTester tester, String words) =>
      tester.widget<Text>(find.text(words)).style!;

  testWidgets('the day, its price large in the line\'s ink, and what is said '
      'of it', (tester) async {
    await show(
      tester,
      const PricePill(
        when: '12/25',
        price: '0.2042',
        more: '比現在貴 2.8%',
        color: AppColors.accent,
      ),
    );
    final price = styleOf(tester, '0.2042');
    expect(price.color, deepOf(AppColors.accent));
    expect(price.fontSize, greaterThan(styleOf(tester, '12/25').fontSize!));
    expect(styleOf(tester, '比現在貴 2.8%'), mutedCaption);
    expect(tester.getSize(find.byType(PricePill)).height, 28);
  });

  testWidgets('more than a remark is as strong as the price; with neither, '
      'the day alone', (tester) async {
    await show(
      tester,
      const PricePill(
        when: '12/25',
        price: null,
        more: '買 1,000 股',
        strong: true,
        color: AppColors.rise,
      ),
    );
    expect(styleOf(tester, '買 1,000 股').color, deepOf(AppColors.rise));
    await show(
      tester,
      const PricePill(when: '12/25', price: null, color: AppColors.rise),
    );
    expect(find.byType(Text), findsOneWidget);
  });
}
