import 'dart:io';

import 'package:domain/pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/statement.dart';

import '../support/statement_pdf.dart';

void main() {
  Statement read(List<List<List<String>>> pages) => readStatementPages(
    linesOf(PdfFile(statementPdf(pages, password: null), inflate: zlib.decode)),
  )!;

  (DateTime, bool, String, int, int, int, int, bool) told(StatementTrade t) =>
      (t.day, t.sell, t.name, t.shares, t.amount, t.fee, t.tax, t.agrees);

  test('a buy and a sale under the headings, over two pages', () {
    final found = read([
      [
        statementRow(
          '114/03/10',
          '集買',
          '示範高股息',
          '1,000',
          '41.35', //
          fee: '20',
          amount: '41,350',
          paid: '41,370(收)',
        ),
        statementRow(
          '114/03/11',
          '普買',
          '測試科技',
          '83',
          '52.45', //
          amount: '4,353',
          paid: '4,354(收)',
        ),
        ['', '', '小計', '1,083', '', '21', '', '', '', '', '', '45,724'],
      ],
      [
        statementRow(
          '114/12/01',
          '集賣',
          '示範高股息',
          '500',
          '45', //
          fee: '12',
          tax: '22',
          amount: '22,500',
          paid: '22,466(付)',
        ),
      ],
    ]);
    expect(found.unread, 0);
    expect(found.trades.map(told), [
      (DateTime.utc(2025, 3, 10), false, '示範高股息', 1000, 41350, 20, 0, true),
      (DateTime.utc(2025, 3, 11), false, '測試科技', 83, 4353, 1, 0, true),
      (DateTime.utc(2025, 12, 1), true, '示範高股息', 500, 22500, 12, 22, true),
    ]);
  });

  test('a sum that names what was paid leaves the rows after it alone', () {
    List<String> row(String day) => statementRow(
      day,
      '集買',
      '示範高股息',
      '1,000',
      '41.35', //
      fee: '20',
      amount: '41,350',
      paid: '41,370(收)',
    );
    final found = read([
      [
        row('114/03/10'),
        // Under the fee, where a sum's own name happens to stand.
        ['', '', '', '', '', '應收付金額'],
        ['', '', '', '', '', '', '', '', '', '', '', '41,370'],
        row('114/03/11'),
      ],
    ]);
    expect(found.trades.map((t) => t.agrees), [true, true]);
  });

  test('a row whose sums differ is said to, one not whole is counted', () {
    final found = read([
      [
        statementRow(
          '114/03/10',
          '集買',
          '示範高股息',
          '1,000',
          '41.35', //
          fee: '20',
          amount: '41,350',
          paid: '99,999(收)',
        ),
        statementRow(
          '114/03/11',
          '券賣',
          '測試科技',
          '1,000',
          '70', //
          amount: '70,000',
          paid: '69,000(付)',
        ),
        statementRow(
          '114/03/12',
          '集買',
          '測試科技',
          '',
          '70', //
          amount: '70,000',
          paid: '70,001(收)',
        ),
      ],
    ]);
    expect(found.trades.map((t) => t.agrees), [false]);
    expect(found.unread, 2);
  });

  test('a page with no such headings has none', () {
    final pdf = PdfFile(
      statementPdf(const [[]], password: null),
      inflate: zlib.decode,
    );
    final lines = [
      for (final page in linesOf(pdf))
        [
          for (final line in page)
            [
              for (final words in line)
                if (words.text != '股數') words,
            ],
        ],
    ];
    expect(readStatementPages(lines), isNull);
  });

  test('a CSV, whatever its columns are called and their order', () {
    const files = [
      '成交日期,買賣別,證券代號,證券名稱,成交股數,成交單價,成交金額,手續費,證交稅,應收付金額\n'
          '2025/03/10,買進,00999,示範高股息,"1,000",41.35,"41,350",20,0,"-41,370"\n'
          '2025/12/01,賣出,00999,示範高股息,500,45,"22,500",12,22,"22,466"\n',
      '客戶,測試\n\n'
          '日期,代號/名稱,買賣,數量,價格,手續費,交易稅\n'
          '1140310,00999 示範高股息,B,1000,41.35,20,0\n'
          '1141201,00999 示範高股息,S,500,45,12,22\n',
    ];
    for (final text in files) {
      final found = readStatementCsv(text)!;
      expect(found.unread, 0);
      expect(found.trades.map((t) => t.code), ['00999', '00999']);
      expect(found.trades.map(told), [
        (DateTime.utc(2025, 3, 10), false, '示範高股息', 1000, 41350, 20, 0, true),
        (DateTime.utc(2025, 12, 1), true, '示範高股息', 500, 22500, 12, 22, true),
      ]);
    }
  });

  test('the stock by its code, its name or both in one cell', () {
    (String?, String) stock(String cell) {
      final [trade] = readStatementCsv(
        '日期,股票名稱,買賣,股數,單價\n2025/3/10,$cell,買,1,10\n',
      )!.trades;
      return (trade.code, trade.name);
    }

    expect(stock('2330'), ('2330', ''));
    expect(stock('2330台積電'), ('2330', '台積電'));
    expect(stock('00679B 測試美債'), ('00679B', '測試美債'));
    expect(stock('測試美債(00679B)'), ('00679B', '測試美債'));
    expect(stock('測試50'), (null, '測試50'));
  });

  test('a day trade is told by its sale', () {
    final trades = readStatementCsv(
      '日期,股名,交易別,股數,單價\n'
      '2025/3/10,測試,沖買,1000,10\n2025/3/10,測試,沖賣,1000,11\n'
      '2025/2/30,測試,普買,1000,10\n',
    )!;
    expect(trades.trades.map((t) => (t.sell, t.dayTrade)), [
      (false, false),
      (true, true),
    ]);
    // No day there is: no row of trades.
    expect(trades.unread, 0);
  });

  test('a trade in two files is one, twice in one file is two', () {
    Statement file(int times) => readStatementCsv(
      '日期,代號,買賣,股數,單價\n${'2025/3/10,2330,買,1000,900\n' * times}',
    )!;
    expect(Statement.together([file(1), file(1)]).trades, hasLength(1));
    expect(Statement.together([file(1), file(2)]).trades, hasLength(2));
  });
}
