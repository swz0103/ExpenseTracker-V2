import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_page.dart';
import 'package:ledger_investments/src/feature/investments_page_book.dart';

import '../support/fake_investments.dart';

void main() {
  final trades = [
    trade('b', EntryType.buy, DateTime.utc(2025, 10, 1), 500000, shares: 1000),
    trade('s', EntryType.sell, DateTime.utc(2026, 2, 1), 70000, shares: 100),
    trade('d', EntryType.dividend, DateTime.utc(2026, 1, 15), 4000),
    trade('g', EntryType.dividend, DateTime.utc(2026, 3, 15), 0, shares: 10),
    trade('r', EntryType.dividend, DateTime.utc(2026, 4, 15), 900, shares: -90),
  ];

  FakeInvestments book({
    int change = 3000,
    bool quoted = true,
    bool hidden = false,
    int realized = 2000,
  }) => FakeInvestments(
    holdings: [
      Holding(
        '2330',
        '台積電',
        shares: 900,
        price: 600,
        cost: 450000,
        change: change,
        dividends: 4000,
        realized: realized,
      ),
    ],
    entries: trades,
    lots: {
      '2330': [
        Lot(Lot.opening, 100, 40000),
        Lot(DateTime.utc(2025, 10, 1), 800, 410000),
      ],
    },
    quoted: {if (quoted) '2330'},
    quotedOn: DateTime.utc(2026, 10, 8),
    hidden: hidden,
  );

  Future<FakeFrame> open(
    WidgetTester tester,
    FakeInvestments book, {
    String code = '2330',
  }) async {
    final frame = FakeFrame(book);
    await onScreen(
      tester,
      HoldingPage(
        book: InvestmentsPageBook(book, frame),
        nav: frame,
        code: code,
      ),
      height: 6000,
    );
    return frame;
  }

  testWidgets('a holding: its price, the chart, the bento, the dividends '
      'and every trade', (tester) async {
    final frame = await open(tester, book());
    expect(find.text('台積電 2330'), findsOneWidget);
    expect(find.text('10/8 收盤'), findsOneWidget);
    expect(find.text('賺了'), findsOneWidget);
    expect(find.text('現在值'), findsOneWidget);
    expect(find.text('交易紀錄'), findsOneWidget);
    expect(find.text('共 6 筆'), findsOneWidget);
    for (final title in ['買進', '賣出', '減資', '配股', '期初持有']) {
      expect(find.textContaining(title), findsWidgets, reason: title);
    }
    expect(find.text('已實現 +2,000'), findsOneWidget);
    expect(find.text('下次 1 月'), findsOneWidget);
    await tester.tap(find.text('賣出').first);
    await tester.tap(find.text('記股息'));
    await tester.tap(find.text('＋ 買進'));
    await tester.tap(find.textContaining('配股'));
    expect(frame.asked, [
      'compose sell 2330 bank',
      'compose dividend 2330 bank',
      'compose buy 2330 bank',
      'show g',
    ]);
  });

  testWidgets('a holding not yet quoted, losing, its amounts hidden', (
    tester,
  ) async {
    await open(
      tester,
      book(change: -3000, quoted: false, hidden: true, realized: 0),
    );
    expect(find.text('尚無收盤價，以成本估算'), findsOneWidget);
    expect(find.textContaining('已實現'), findsNothing);
    // The trade rows' shares and price are dotted too (R108-7).
    for (final clear in ['1,000 股', '100 股', '90 股', '10 股', '× 500']) {
      expect(find.textContaining(clear), findsNothing, reason: clear);
    }
    expect(find.textContaining('股 ×'), findsWidgets);
  });

  testWidgets('a holding falling today', (tester) async {
    await open(tester, book(change: -3000));
    expect(find.textContaining('▼'), findsWidgets);
  });

  testWidgets('a stock sold out: what it made, and its trades', (tester) async {
    final sold = FakeInvestments(
      entries: trades,
      ever: {
        '2330': const Holding(
          '2330',
          '台積電',
          shares: 0,
          price: 600,
          cost: 0,
          change: 0,
          dividends: 4000,
          realized: 8000,
        ),
      },
    );
    await open(tester, sold);
    expect(find.text('已賣光'), findsOneWidget);
    expect(find.textContaining('已實現 +8,000 · 股息 '), findsOneWidget);
    await open(tester, FakeInvestments(), code: '9999');
    expect(find.text('9999'), findsOneWidget);
  });
}
