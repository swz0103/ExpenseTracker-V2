import 'package:expense_tracker/src/core/charts/waterfall.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final weeks = [
    (DateTime.utc(2026, 9, 27), 100),
    (DateTime.utc(2026, 10, 4), -40),
  ];

  Future<CustomPainter> painted(
    WidgetTester tester, {
    int balance = 1000,
    String currency = 'TWD',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Waterfall(
            weeks: weeks,
            balance: balance,
            currency: currency,
            selected: 1,
            onSelect: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(Waterfall),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
  }

  testWidgets('the same weeks with another balance or currency are drawn '
      'again', (tester) async {
    final first = await painted(tester);
    expect((await painted(tester)).shouldRepaint(first), isFalse);
    expect((await painted(tester, balance: 2000)).shouldRepaint(first), isTrue);
    expect(
      (await painted(tester, currency: 'USD')).shouldRepaint(first),
      isTrue,
    );
  });
}
