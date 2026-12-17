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

  testWidgets('UX-04: with no income there is no 結餘率 to show', (tester) async {
    await show(tester, 0, 0);
    expect(find.textContaining('結餘率'), findsNothing);
    await show(tester, 0, 300);
    expect(find.textContaining('結餘率'), findsNothing);
    await show(tester, 1000, 300);
    expect(find.text('結餘率 70%'), findsOneWidget);
  });

  testWidgets('a 結餘率 far below zero is said in words, the balance as it '
      'is', (tester) async {
    await show(tester, 52000, 1000017641);
    expect(find.text('結餘率 低於 -999%'), findsOneWidget);
    expect(find.textContaining('1923011'), findsNothing);
    await show(tester, 1000, 20000);
    expect(find.text('結餘率 -1900%'), findsNothing);
    expect(find.text('結餘率 低於 -999%'), findsOneWidget);
    await show(tester, 1000, 1500);
    expect(find.text('結餘率 -50%'), findsOneWidget);
  });
}
