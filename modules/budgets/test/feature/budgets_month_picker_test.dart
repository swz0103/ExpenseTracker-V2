import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/feature/budgets_month_picker.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';

/// A whole budget of 1,000 warned at half: August over it, September
/// well within, October past the warning.
FakeBook _book() => FakeBook(
  today: DateTime.utc(2026, 10, 10),
  entries: [
    spend('a', 1200, month: 8),
    spend('s', 300, month: 9),
    spend('o', 600),
  ],
  budgets: const [Budget(allSpending, 1000, warning: 50)],
);

void main() {
  testWidgets('each month says how much of its budget was used, red over '
      "it and gold from the budget's own warning share", (tester) async {
    YearMonth? picked;
    await tester.pumpWidget(
      onScreen(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await Navigator.of(context).push<YearMonth>(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    body: BudgetMonthPicker(
                      book: pageBook(_book()),
                      chosen: YearMonth(2026, 10),
                      first: YearMonth(2026, 8),
                      last: YearMonth(2026, 10),
                    ),
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    Color? toneOf(String text) =>
        tester.widget<Text>(find.text(text)).style!.color;
    expect(find.text('2026'), findsOneWidget);
    expect(toneOf('超支'), AppColors.negative);
    // 30% is within, 60% past the 50% warning: not only from nine in ten.
    expect(toneOf('30%'), AppColors.muted);
    expect(toneOf('60%'), AppColors.goldText);
    // No year before or after the book's months.
    final arrows = tester.widgetList<IconButton>(find.byType(IconButton));
    expect(arrows.every((b) => b.onPressed == null), isTrue);
    // A month outside them cannot be picked; one inside is.
    await tester.tap(find.text('7 月'));
    await tester.pumpAndSettle();
    expect(picked, isNull);
    await tester.tap(find.text('9 月'));
    await tester.pumpAndSettle();
    expect(picked, YearMonth(2026, 9));
  });
}
