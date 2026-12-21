import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/widgets/balance_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Batches implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  final book = Ledger(
    today: DateTime.utc(2026, 10, 4),
    accounts: const [Account('cash', '現金', AccountKind.cash, 0)],
    categories: const [],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Batches(),
  );

  Future<void> show(WidgetTester tester, int income, int expense) =>
      tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: BalanceHero(
              ledger: book,
              icon: Glyph.wallet,
              label: '本月結餘',
              income: income,
              expense: expense,
            ),
          ),
        ),
      );

  testWidgets('UX-04: with no income there is no share kept to show', (
    tester,
  ) async {
    await show(tester, 0, 0);
    expect(find.textContaining('存下'), findsNothing);
    await show(tester, 0, 300);
    expect(find.textContaining('存下'), findsNothing);
    expect(find.textContaining('多花'), findsNothing);
    await show(tester, 1000, 300);
    expect(find.text('存下 70%'), findsOneWidget);
    await show(tester, 1000, 1000);
    expect(find.text('存下 0%'), findsOneWidget);
  });

  testWidgets('what is left is the figure, red when below nothing; what '
      'came in and went out under the bar, each in its colour', (tester) async {
    Color? colourOf(String words) =>
        tester.widget<Text>(find.text(words)).style?.color;
    await show(tester, 1000, 300);
    expect(find.text('700'), findsOneWidget);
    expect(colourOf('700'), AppColors.ink);
    expect(colourOf('1,000'), AppColors.positive);
    expect(colourOf('300'), AppColors.negative);
    await show(tester, 1000, 1500);
    expect(find.text('\u2212500'), findsOneWidget);
    expect(colourOf('\u2212500'), AppColors.negative);
    expect(colourOf('1,500'), AppColors.negative);
    // Hidden, no amount is written at all.
    book.amounts.toggle();
    addTearDown(book.amounts.toggle);
    await show(tester, 1000, 1500);
    for (final figure in ['\u2212500', '1,000', '1,500']) {
      expect(find.text(figure), findsNothing, reason: figure);
    }
  });

  testWidgets('more out than in is 多花, far past the income said in words, '
      'the balance as it is', (tester) async {
    await show(tester, 52000, 1000017641);
    expect(find.text('多花 超過 999%'), findsOneWidget);
    expect(find.textContaining('1923011'), findsNothing);
    await show(tester, 1000, 20000);
    expect(find.text('多花 1900%'), findsNothing);
    expect(find.text('多花 超過 999%'), findsOneWidget);
    await show(tester, 1000, 1500);
    expect(find.text('多花 50%'), findsOneWidget);
  });
}
