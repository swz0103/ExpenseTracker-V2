import 'package:design/theme.dart';
import 'package:design/invest_colors.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/stock_card.dart';

import '../support/fake_investments.dart';

void main() {
  const held = Holding(
    '2330',
    '台積電',
    shares: 100,
    price: 1050,
    cost: 50000,
    change: 800,
  );
  const soldOut = Holding(
    '2317',
    '鴻海',
    shares: 0,
    price: 100,
    cost: 0,
    change: 0,
    realized: 3000,
    dividends: 500,
  );

  Future<void> open(
    WidgetTester tester,
    Holding held, {
    bool hidden = false,
    bool quoted = true,
    String? name,
    VoidCallback? onTap,
    VoidCallback? onRename,
  }) => onScreen(
    tester,
    Center(
      child: SizedBox(
        width: 156,
        child: StockCard(
          book: pageBook(
            FakeInvestments(quoted: {if (quoted) held.code}, hidden: hidden),
          ),
          held: held,
          name: name ?? held.name,
          onTap: onTap ?? () {},
          onRename: onRename ?? () {},
        ),
      ),
    ),
  );

  Color? colorOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style?.color;

  testWidgets('a held stock: its name and code, the close in red, how far a '
      'share moved and how many there are, no worth and no percent', (
    tester,
  ) async {
    await open(tester, held);
    expect(find.text('台積電'), findsOneWidget);
    expect(find.text('2330'), findsOneWidget);
    expect(colorOf(tester, '1,050'), AppColors.rise);
    // The move in the close's colour, the shares quiet beside it.
    expect(colorOf(tester, '▲8.00'), AppColors.rise);
    expect(colorOf(tester, '· 100 股'), AppColors.muted);
    expect(find.textContaining('105,000'), findsNothing);
    expect(find.textContaining('%'), findsNothing);
    final fill = tester.widget<Material>(
      find.descendant(
        of: find.byType(StockCard),
        matching: find.byType(Material),
      ),
    );
    expect(fill.color, InvestColors.card);
    // Everything in the middle of the card.
    final middle = tester.getCenter(find.byType(StockCard)).dx;
    expect(tester.getCenter(find.text('1,050')).dx, closeTo(middle, 1));
    final line = tester
        .getRect(find.text('▲8.00'))
        .expandToInclude(tester.getRect(find.text('· 100 股')));
    expect(line.center.dx, closeTo(middle, 1));
  });

  testWidgets('a fall is green with ▼; no move plain with neither', (
    tester,
  ) async {
    await open(
      tester,
      const Holding('1', '跌', shares: 10, price: 9, cost: 1, change: -5),
    );
    expect(colorOf(tester, '9'), AppColors.fall);
    expect(colorOf(tester, '▼0.50'), AppColors.fall);
    await open(
      tester,
      const Holding('1', '平', shares: 10, price: 9, cost: 1, change: 0),
    );
    expect(colorOf(tester, '0.00'), AppColors.ink);
    expect(colorOf(tester, '9'), AppColors.ink);
  });

  testWidgets('no close yet: no way and no move', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, held, quoted: false);
    expect(colorOf(tester, '1,050'), AppColors.ink);
    expect(colorOf(tester, '—'), AppColors.muted);
    expect(
      tester.getSemantics(find.byType(StockCard)).label,
      '台積電，2330，股價 1,050，尚無收盤價，以成本估算，100 股',
    );
    semantics.dispose();
  });

  testWidgets('sold out: what it made in all, its realised gain and its '
      'dividends', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, soldOut);
    expect(colorOf(tester, '+3,500'), AppColors.rise);
    expect(find.text('已實現＋股息'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(StockCard)).label,
      '鴻海，2317，已賣光，已實現＋股息，賺 3,500 元',
    );
    semantics.dispose();
  });

  testWidgets('read in one breath, the way in words; hidden, neither the '
      'way nor the shares', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, held);
    expect(
      tester.getSemantics(find.byType(StockCard)).label,
      '台積電，2330，股價 1,050，漲 8.00，100 股',
    );
    await open(tester, held, hidden: true);
    expect(colorOf(tester, '1,050'), AppColors.ink);
    // Which way it went is hidden with the amounts.
    expect(colorOf(tester, '8.00'), AppColors.ink);
    expect(find.text('· •••• 股'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(StockCard)).label,
      '台積電，2330，股價 1,050，漲跌 8.00，金額已隱藏 股',
    );
    await open(tester, soldOut, hidden: true);
    expect(colorOf(tester, '••••'), AppColors.ink);
    semantics.dispose();
  });

  testWidgets('a tap opens it; a long press renames it, and so does the '
      'screen reader\'s 改簡稱', (tester) async {
    final semantics = tester.ensureSemantics();
    var opened = 0, renamed = 0;
    await open(tester, held, onTap: () => opened++, onRename: () => renamed++);
    await tester.tap(find.byType(StockCard));
    expect((opened, renamed), (1, 0));
    await tester.longPress(find.byType(StockCard));
    expect((opened, renamed), (1, 1));
    final node = tester.getSemantics(find.byType(StockCard));
    expect(node.getSemanticsData().customSemanticsActionIds, [
      CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: '改簡稱'),
      ),
    ]);
    semantics.dispose();
  });

  testWidgets('a stock with no name goes by its code once', (tester) async {
    await open(
      tester,
      const Holding('9999', '', shares: 1, price: 9, cost: 1, change: 0),
      name: '9999',
    );
    expect(find.text('9999'), findsOneWidget);
  });

  testWidgets('a group: its name and count as a heading, the most money '
      'first, two to a row', (tester) async {
    final semantics = tester.ensureSemantics();
    final opened = <String>[];
    final renamed = <String>[];
    await onScreen(
      tester,
      StockGroup(
        book: pageBook(FakeInvestments(quoted: {'1', '2', '3'})),
        name: '個股',
        stocks: const [
          Holding('1', '少', shares: 1, price: 10, cost: 1, change: 0),
          Holding('2', '多', shares: 9, price: 20, cost: 1, change: 0),
          Holding('3', '中', shares: 5, price: 15, cost: 1, change: 0),
        ],
        names: const {'1': '少少', '2': '多', '3': '中'},
        onOpen: (h) => opened.add(h.code),
        onRename: (h) => renamed.add(h.code),
      ),
    );
    expect(
      find.semantics.byPredicate(
        (n) => n.label == '個股 · 3 檔' && n.flagsCollection.isHeader,
      ),
      findsOne,
    );
    expect(
      [
        for (final card in tester.widgetList<StockCard>(find.byType(StockCard)))
          card.name,
      ],
      ['多', '中', '少少'],
    );
    final most = tester.getRect(find.byType(StockCard).first);
    final next = tester.getRect(find.byType(StockCard).at(1));
    expect(next.top, most.top);
    expect(next.left, greaterThan(most.right));
    expect(next.width, most.width);
    await tester.tap(find.text('中'));
    expect(opened, ['3']);
    await tester.longPress(find.text('中'));
    expect(renamed, ['3']);
    semantics.dispose();
  });
}
