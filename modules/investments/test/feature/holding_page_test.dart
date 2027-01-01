import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/past_splits.dart';
import 'package:ledger_investments/src/feature/holding_page.dart';
import 'package:ledger_investments/src/feature/holding_price_chart.dart';
import 'package:ledger_investments/src/feature/holding_trades.dart';
import 'package:ledger_investments/src/feature/investments_page_book.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart';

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
        looks: fakeLooks(),
      ),
      height: 6000,
    );
    return frame;
  }

  testWidgets('a holding: its name over its code, its price, the chart, the '
      'figures, the dividends and every trade', (tester) async {
    final frame = await open(tester, book());
    expect(find.text('台積電'), findsOneWidget);
    expect(find.text('2330 · 個股'), findsOneWidget);
    expect(find.text('現價 · 10/8 收盤'), findsOneWidget);
    expect(find.text('600'), findsOneWidget);
    expect(find.byType(HoldingPriceChart), findsOneWidget);
    // 900 shares at 600 for 450,000: 500 a share, 90,000 made.
    for (final figure in [
      '市值',
      '540,000',
      '900 股',
      '損益',
      '+90,000',
      '▲\u00A020.0%',
      '均價',
      '500',
      '成本 450,000',
    ]) {
      expect(find.text(figure), findsOneWidget, reason: figure);
    }
    expect(find.text('已實現 +2,000'), findsOneWidget);
    expect(find.text('下次 1 月'), findsOneWidget);
    // A trade over its day and price; no row draws a card of its own.
    expect(find.text('交易紀錄'), findsOneWidget);
    expect(find.text('共 6 筆'), findsOneWidget);
    expect(find.byType(HoldingTradeRow), findsNWidgets(6));
    for (final line in [
      '買進 · 1,000 股',
      '2025/10/1 · 成交價 500',
      '賣出 · 100 股',
      '2026/2/1 · 成交價 700',
      '減資 · 90 股',
      '配股 · 10 股',
      '2026/1/15',
      '期初持有 · 100 股',
      '開始記帳前就有',
      '成本 40,000',
    ]) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
    // The line down the marks runs from the newest to the oldest.
    final rows = tester.widgetList<HoldingTradeRow>(
      find.byType(HoldingTradeRow),
    );
    expect([for (final r in rows) r.above], [false, ...List.filled(5, true)]);
    expect([for (final r in rows) r.below], [...List.filled(5, true), false]);
    await tester.tap(find.text('賣出'));
    await tester.tap(find.text('記股息'));
    await tester.tap(find.text('買進'));
    await tester.tap(find.text('配股 · 10 股'));
    expect(frame.asked, [
      'compose sell 2330 bank',
      'compose dividend 2330 bank',
      'compose buy 2330 bank',
      'show g',
    ]);
  });

  testWidgets('a holding is read out in words, figures and trades', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, book());
    final said = [
      for (final node
          in find.semantics.byPredicate((n) => n.label.isNotEmpty).evaluate())
        node.label.replaceAll('\n', '，'),
    ];
    for (final line in [
      '現價 · 10/8 收盤，600 元，漲 3.33 · +0.6%',
      '市值，540,000 元，900 股，10/8 漲 3,000 元',
      '損益，賺 90,000 元，賺 20.0%',
      '均價，500 元，成本 450,000 元',
      '買進 · 1,000 股，2025/10/1 · 成交價 500，負 500,000 元',
      '股息，2026/1/15，正 4,000 元',
      '期初持有 · 100 股，開始記帳前就有，成本 40,000 元',
    ]) {
      expect(said, contains(startsWith(line)), reason: line);
    }
    semantics.dispose();
  });

  testWidgets('an ETF says so; a stock whose name is not known is its code', (
    tester,
  ) async {
    final etf = FakeInvestments(
      holdings: const [
        Holding(
          '0050',
          '元大台灣50',
          shares: 10,
          price: 200,
          cost: 1900,
          change: 0,
        ),
        Holding('9999', '9999', shares: 10, price: 5, cost: 50, change: 0),
      ],
      etfs: {'0050'},
    );
    await open(tester, etf, code: '0050');
    expect(find.text('元大台灣50'), findsOneWidget);
    expect(find.text('0050 · ETF'), findsOneWidget);
    await open(tester, etf, code: '9999');
    expect(find.text('9999'), findsOneWidget);
    expect(find.text('個股'), findsOneWidget);
  });

  testWidgets('a holding not yet quoted, losing, its amounts hidden', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      book(change: -3000, quoted: false, hidden: true, realized: 0),
    );
    expect(find.text('現價'), findsOneWidget);
    expect(find.text('尚無收盤價，以成本估算'), findsOneWidget);
    expect(find.textContaining('已實現'), findsNothing);
    // No close, no day's change.
    expect(find.textContaining('10/8'), findsNothing);
    // The trade rows' shares and price are dotted too, and the
    // average cost.
    for (final clear in ['1,000 股', '100 股', '90 股', '10 股', '價 500']) {
      expect(find.textContaining(clear), findsNothing, reason: clear);
    }
    expect(find.text('500'), findsNothing);
    expect(find.text('買進 · •••• 股'), findsOneWidget);
    expect(find.text('2025/10/1 · 成交價 ••••'), findsOneWidget);
    // Dots are never read as dots.
    final said = [
      for (final node
          in find.semantics.byPredicate((n) => n.label.isNotEmpty).evaluate())
        node.label,
    ].join('\n');
    expect(said, isNot(contains('•')));
    expect(said, contains('成交價 金額已隱藏'));
    semantics.dispose();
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
    expect(find.text('台積電'), findsOneWidget);
    expect(find.text('已賣光'), findsOneWidget);
    expect(find.text('+12,000'), findsOneWidget);
    expect(find.text('已實現 +8,000 · 股息 4,000'), findsOneWidget);
    expect(find.byType(HoldingPriceChart), findsNothing);
    await open(tester, FakeInvestments(), code: '9999');
    expect(find.text('9999'), findsOneWidget);
  });

  testWidgets('a past trade says so and opens on its own sheet; a split kept '
      'beside it is not to change', (tester) async {
    final of = FakeInvestments(
      holdings: const [
        Holding('0050', '元大台灣50', shares: 1200, price: 60, cost: 0, change: 0),
      ],
      entries: [
        past('u', shares: 900, amount: 40000),
        past('b', shares: 75, amount: 11000, day: DateTime.utc(2024, 3, 4)),
      ],
    );
    of.entries.addAll(splitsKept('0050', of.entries, today: of.today));
    final frame = await open(tester, of, code: '0050');
    expect(find.text('過往 不記得日期 · 成交價 44.44'), findsOneWidget);
    expect(find.textContaining('過往 2024/3/4'), findsOneWidget);
    await tester.tap(find.text('分割 · 225 股'));
    await tester.pumpAndSettle();
    expect(find.text('改過往投資'), findsNothing);
    await tester.tap(find.text('買進 · 75 股'));
    await tester.pumpAndSettle();
    expect(find.text('改過往投資'), findsOneWidget);
    expect(frame.asked, isEmpty);
  });
}
