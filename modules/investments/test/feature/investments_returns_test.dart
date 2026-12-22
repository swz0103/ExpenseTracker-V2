import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/dividend_bars.dart';
import 'package:ledger_investments/src/feature/dividend_timeline.dart';
import 'package:ledger_investments/src/feature/investments_returns.dart';

import '../support/fake_investments.dart';

void main() {
  testWidgets('no dividends: what the outlook would show, and what came', (
    tester,
  ) async {
    await onScreen(tester, InvestReturns(book: pageBook(FakeInvestments())));
    expect(find.text('記下領到的股息後，這裡會推估接下來 12 個月的配息'), findsOneWidget);
    expect(find.text('一年預估配息'), findsNothing);
    expect(find.text('每月約'), findsNothing);
    expect(find.text('今年已領'), findsOneWidget);
    expect(find.byType(DividendBars), findsNothing);
  });

  testWidgets('a dividend last January is expected next January', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final book = FakeInvestments(
      holdings: const [
        Holding(
          '0056',
          '高股息',
          shares: 1000,
          price: 30,
          cost: 30000,
          change: 0,
          dividends: 1500,
        ),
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
      // Last year's is not this year's.
      paid: {(2025, 11): 300, (2026, 1): 1200, (2026, 10): 70},
    );
    await onScreen(tester, InvestReturns(book: pageBook(book)));
    expect(tester.getSemantics(find.text('一年預估配息')).label, '一年預估配息\n約 1,200 元');
    // A twelfth of it a month.
    expect(find.text('每月約'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('1,270'), findsOneWidget);
    expect(find.text('本月 70'), findsOneWidget);
    expect(find.text('累計已領'), findsOneWidget);
    expect(find.text('1,500'), findsOneWidget);
    expect(find.byType(DividendBars), findsOneWidget);
    expect(find.byType(DividendTimeline), findsOneWidget);
    expect(find.text('依去年同月的配息推估，實際以公司公告為準'), findsOneWidget);
    semantics.dispose();
  });
}
