import 'package:design/page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    bool full = false,
    double text = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(text)),
        child: Scaffold(
          body: MonthSwitch(month: (2026, 10), onChanged: (_) {}, full: full),
        ),
      ),
    ),
  );

  testWidgets('beside a title the month is short; on its own row in words', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('2026 / 10'), findsOneWidget);
    await show(tester, full: true);
    expect(find.text('2026 年 10 月'), findsOneWidget);
    // At twice the text the short form, which fits a 320 dp phone.
    await show(tester, full: true, text: 2);
    expect(find.text('2026 / 10'), findsOneWidget);
  });

  testWidgets('the next month is greyed out past the latest', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonthSwitch(
            month: (2026, 10),
            latest: (2026, 10),
            onChanged: (_) {},
          ),
        ),
      ),
    );
    final buttons = tester.widgetList<IconButton>(find.byType(IconButton));
    expect([for (final b in buttons) b.onPressed != null], [true, false]);
  });
}
