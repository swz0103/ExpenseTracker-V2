import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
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
  testWidgets('幫哪個設額度 offers 投資買進 first, until it has a limit', (tester) async {
    Future<void> open(List<Budget> budgets) async {
      await tester.pumpWidget(
        onScreen(
          BudgetAddLimit(
            key: UniqueKey(),
            book: pageBook(FakeBook(budgets: budgets)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open(const []);
    final investing = tester.getTopLeft(find.text('投資買進'));
    final food = tester.getTopLeft(find.text('飲食'));
    expect(investing.dx, lessThan(food.dx));
    expect(investing.dy, food.dy);
    await open(const [Budget(allInvesting, 5000)]);
    expect(find.text('投資買進'), findsNothing);
    expect(find.text('飲食'), findsOneWidget);
    // With every category set, buying shares can still be.
    await open(const [Budget('飲食', 1), Budget('早餐', 1), Budget('交通', 1)]);
    expect(find.text('投資買進'), findsOneWidget);
  });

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
                      chosen: YearMonth(2026, 7),
                      first: YearMonth(2026, 7),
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
    // Its one year, with no other to go to.
    expect(find.text('2026 年'), findsOneWidget);
    expect(find.byType(ChoicePill), findsNothing);
    expect(toneOf('超支'), AppColors.negative);
    // 30% is within, 60% past the 50% warning: not only from nine in ten.
    expect(toneOf('30%'), AppColors.muted);
    expect(toneOf('60%'), AppColors.goldText);
    // A month outside them cannot be picked; one inside is.
    await tester.tap(find.text('6 月'));
    await tester.pumpAndSettle();
    expect(picked, isNull);
    await tester.tap(find.text('9 月'));
    await tester.pumpAndSettle();
    expect(picked, YearMonth(2026, 9));
  });
}
