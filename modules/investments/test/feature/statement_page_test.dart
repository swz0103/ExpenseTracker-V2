import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/stock_names.dart';
import 'package:ledger_investments/src/feature/statement_page.dart';

import '../support/past_scope.dart';
import '../support/statement_pdf.dart';
import '../support/statements.dart';

/// The trades a statement was read to, to tick before any is kept.
void main() {
  Finder row(String name) => find.ancestor(
    of: find.textContaining(name),
    matching: find.byType(StatementTradeRow),
  );
  bool ticked(WidgetTester tester, String name) =>
      tester.widget<StatementTradeRow>(row(name)).ticked;

  testWidgets('the trades of a statement, ticked and added as one change', (
    tester,
  ) async {
    final of = await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [bought, sold],
          ], password: null),
        ],
      ),
    );
    expect(find.text('1 個檔案，讀到'), findsOneWidget);
    expect(find.text('都跟淨收付對得起來'), findsOneWidget);
    expect(find.text('2024/3/11 買進 83 股 · 120.5'), findsOneWidget);
    // What was paid, and what was received.
    expect(find.text('10,015'), findsOneWidget);
    expect(find.text('114,492'), findsOneWidget);
    await tapOn(tester, '加入 2 筆');
    final [buy, sale] = of.entries;
    expect(
      (buy.holding, buy.shares, buy.amount, buy.fee, buy.date),
      ('0050', 83, 10001, 14, DateTime.utc(2024, 3, 11)),
    );
    expect(
      (sale.type, sale.holding, sale.amount, sale.fee, sale.tax),
      (EntryType.sell, '2330', 115000, 163, 345),
    );
    expect(of.entries.every((e) => e.isPast), isTrue);
    expect(find.text('加了 2 筆過往投資'), findsOneWidget);
    await tapOn(tester, '復原');
    expect(of.entries, isEmpty);
  });

  testWidgets('a trade says its price as written, and keeps it', (
    tester,
  ) async {
    final of = await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [
              bought,
              sold,
              // 3 shares at 96.35 come to 289: a third of that is 96.33.
              statementRow(
                '113/07/01',
                '集買',
                '台積電',
                '3',
                '96.35',
                fee: '0',
                amount: '289',
                paid: '-289',
              ),
              // An average of several fills, to the ten-thousandth.
              statementRow(
                '113/07/02',
                '集買',
                '台積電',
                '7',
                '1,096.3571',
                fee: '0',
                amount: '7,674',
                paid: '-7,674',
              ),
            ],
          ], password: null),
        ],
      ),
    );
    expect(find.text('2024/7/1 買進 3 股 · 96.35'), findsOneWidget);
    expect(find.text('2024/7/2 買進 7 股 · 1,096.3571'), findsOneWidget);
    await tapOn(tester, '加入 4 筆');
    // The price stays with the trade where its sum does not tell it.
    expect(of.entries.map((e) => e.price), [120.5, 96.35, 1096.3571, null]);
  });

  testWidgets('a trade says its fee and tax', (tester) async {
    await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [
              bought,
              sold,
              statementRow(
                '113/07/01',
                '集買',
                '台積電',
                '3',
                '96.35',
                fee: '0',
                amount: '289',
                paid: '-289',
              ),
            ],
          ], password: null),
        ],
      ),
    );
    // What the sum beside it holds besides the shares.
    expect(find.text('含手續費 14'), findsOneWidget);
    expect(find.text('已扣手續費 163、交易稅 345'), findsOneWidget);
    // Nothing is said of a trade that cost nothing more.
    expect(find.textContaining('手續費'), findsNWidgets(2));
  });

  testWidgets('a name no list has is chosen once for every row of it', (
    tester,
  ) async {
    final of = statementBook(
      files: [
        statementPdf([
          [bought, unknown, unknown],
        ], password: null),
      ],
    )..past.names = StockNames(const {'0050': '元大台灣50', '3999': '示範精密工業'});
    // Cut short, it is the only one that begins so.
    await start(tester, of);
    expect(find.text('加入 3 筆'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    of.past.names = StockNames(const {'0050': '元大台灣50'});
    await tapOn(tester, statementsButton);
    expect(find.text('加入 1 筆'), findsOneWidget);
    expect(find.text('點這裡選是哪一檔'), findsNWidgets(2));
    await tester.tap(row('示範精密').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '3999');
    await tester.pumpAndSettle();
    await tapOn(tester, '用代號 3999');
    expect(find.text('加入 3 筆'), findsOneWidget);
    await tapOn(tester, '加入 3 筆');
    expect(of.entries.map((e) => e.holding), ['0050', '3999', '3999']);
  });

  testWidgets('the picker closed leaves the row as it was', (tester) async {
    await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [unknown],
          ], password: null),
        ],
      ),
    );
    await tester.tap(row('示範精密'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(ticked(tester, '示範精密'), isFalse);
    expect(find.text('加入 0 筆'), findsOneWidget);
  });

  testWidgets('one whose figures differ waits to be ticked', (tester) async {
    final of = await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [differs, bought],
          ], password: null),
        ],
      ),
    );
    expect(find.text('1 筆金額對不起來，先沒勾'), findsOneWidget);
    expect(find.text('金額對不起來'), findsOneWidget);
    expect(ticked(tester, '台積電'), isFalse);
    await tester.tap(row('台積電'));
    await tester.pumpAndSettle();
    await tester.tap(row('元大台灣50'));
    await tester.pumpAndSettle();
    await tapOn(tester, '加入 1 筆');
    expect(of.entries.single.amount, 8500);
  });

  testWidgets('what the book has already is listed apart, not ticked', (
    tester,
  ) async {
    await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [bought, sold],
          ], password: null),
        ],
        entries: [
          past('b', shares: 83, amount: 10001, day: DateTime.utc(2024, 3, 11)),
        ],
      ),
    );
    expect(find.text('帳本裡已經有了'), findsOneWidget);
    expect(ticked(tester, '元大台灣50 '), isFalse);
    expect(find.text('加入 1 筆'), findsOneWidget);
    expect(
      tester.getTopLeft(row('台積電')).dy,
      lessThan(tester.getTopLeft(row('元大台灣50 ')).dy),
    );
  });

  testWidgets('rows it could not read are counted', (tester) async {
    await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [
              bought,
              statementRow(
                '113/07/01',
                '券賣',
                '台積電',
                '1,000',
                '900', //
                amount: '900,000',
                paid: '900,000',
              ),
            ],
          ], password: null),
        ],
      ),
    );
    expect(find.text('另有 1 筆看不懂，沒有列出'), findsOneWidget);
  });

  testWidgets('with amounts hidden, its figures are dots', (tester) async {
    await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [bought],
          ], password: null),
        ],
        hidden: true,
      ),
    );
    for (final words in ['10,015', '83 股', '120.5', '手續費 14']) {
      expect(find.textContaining(words), findsNothing);
    }
  });
}
