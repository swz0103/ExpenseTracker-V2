import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/feature/investments_returns.dart';

import '../support/fake_investments.dart';

void main() {
  testWidgets('no dividends: what the outlook would show', (tester) async {
    await onScreen(tester, InvestReturns(book: pageBook(FakeInvestments())));
    expect(find.text('記下領到的股息後，這裡會推估接下來 12 個月的配息'), findsOneWidget);
  });

  testWidgets('a dividend last January is expected next January', (
    tester,
  ) async {
    final book = FakeInvestments(
      holdings: const [
        Holding('0056', '高股息', shares: 1000, price: 30, cost: 30000, change: 0),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 6, 1),
          30000,
          code: '0056',
          shares: 1000,
        ),
        trade(
          'd',
          EntryType.dividend,
          DateTime.utc(2026, 1, 15),
          1200,
          code: '0056',
        ),
      ],
    );
    await onScreen(tester, InvestReturns(book: pageBook(book)));
    expect(find.text('預計配息'), findsOneWidget);
    expect(find.text('10 月 – 明年 10 月'), findsOneWidget);
    expect(find.text('一年內合計約'), findsOneWidget);
    expect(find.text('1 月是下一次'), findsOneWidget);
  });
}
