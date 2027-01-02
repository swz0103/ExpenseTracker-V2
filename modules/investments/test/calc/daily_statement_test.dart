import 'dart:io';

import 'package:domain/pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/statement.dart';

import '../support/daily_statement_pdf.dart';

// A statement of one day: the day is not beside each trade but once, over
// them all, and what was paid is on a line of its own over the trade's.
void main() {
  Statement? read(
    List<List<DailyRow>> pages, {
    List<String> days = const ['2025/03/12'],
    String dayOver = '成交日期',
    List<String> settles = const ['2025/03/14'],
  }) => readStatementPages(
    linesOf(
      PdfFile(
        dailyStatementPdf(
          pages,
          days: days,
          dayOver: dayOver,
          settles: settles,
          password: null,
        ),
        inflate: zlib.decode,
      ),
      every: true,
    ),
  );

  (DateTime, bool, String, int, int, int, int, bool) told(StatementTrade t) =>
      (t.day, t.sell, t.name, t.shares, t.amount, t.fee, t.tax, t.agrees);

  const bought = (
    name: '示範永續高股息',
    kind: '集買',
    shares: '1,012',
    price: '20.55',
    amount: '20,796',
    fee: '8',
    tax: '0',
    paid: '-20,804',
  );
  const sold = (
    name: '測試精選高息',
    kind: '集賣',
    shares: '30',
    price: '40.10',
    amount: '1,203',
    fee: '1',
    tax: '*1',
    paid: '1,201',
  );

  test('the day over the trades is the day of each', () {
    final found = read([
      [bought, sold],
    ])!;
    expect(found.trades.map(told), [
      (DateTime.utc(2025, 3, 12), false, '示範永續高股息', 1012, 20796, 8, 0, true),
      (DateTime.utc(2025, 3, 12), true, '測試精選高息', 30, 1203, 1, 1, true),
    ]);
    // The sums under them are no trades, and are not said to be unread.
    expect(found.unread, 0);
  });

  test('the price is the one written, not the sum over the shares', () {
    // 3 shares at 96.35 come to 289: a third of that is 96.33.
    const few = (
      name: '測試精選高息',
      kind: '集買',
      shares: '3',
      price: '96.35',
      amount: '289',
      fee: '1',
      tax: '0',
      paid: '-290',
    );
    const unpriced = (
      name: '測試精選高息',
      kind: '集買',
      shares: '3',
      price: '',
      amount: '289',
      fee: '1',
      tax: '0',
      paid: '-290',
    );
    final found = read([
      [few, unpriced],
    ])!;
    expect(found.trades.map((t) => t.price), [96.35, null]);
    expect(found.trades.map((t) => t.agrees), [true, true]);
  });

  test('what was paid, over its own trade, is held against the rest', () {
    DailyRow paying(DailyRow row, String paid) => (
      name: row.name,
      kind: row.kind,
      shares: row.shares,
      price: row.price,
      amount: row.amount,
      fee: row.fee,
      tax: row.tax,
      paid: paid,
    );
    final found = read([
      [paying(bought, '-20,904'), sold, paying(sold, '1,301')],
    ])!;
    expect(found.trades.map((t) => t.agrees), [false, true, false]);
  });

  test('the day holds for the pages after', () {
    final found = read([
      [bought],
      [sold],
    ])!;
    expect(found.trades.map((t) => t.day), [
      DateTime.utc(2025, 3, 12),
      DateTime.utc(2025, 3, 12),
    ]);
    expect(found.trades.map((t) => t.agrees), [true, true]);
  });

  test('a day said twice is one; two days are not chosen between', () {
    final twice = read(
      [
        [bought],
      ],
      days: const ['2025/03/12', '114/03/12'],
    )!;
    expect(twice.trades.single.day, DateTime.utc(2025, 3, 12));

    final two = read(
      [
        [bought, sold],
      ],
      days: const ['2025/03/12', '2025/03/13'],
    )!;
    expect(two.trades, isEmpty);
    expect(two.unread, 2);
  });

  test('the day it is settled on is not the day of the trade', () {
    expect(
      read([
        [bought],
      ], dayOver: '交割日期'),
      isNull,
    );
  });

  test('each is settled on the day the statement says, and on none where it '
      'says none, or two', () {
    List<DateTime?> settled(List<String> said, {List<String>? days}) => [
      for (final t in read(
        [
          [bought, sold],
        ],
        settles: said,
        days: days ?? const ['2025/03/12'],
      )!.trades)
        t.settles,
    ];
    final friday = DateTime.utc(2025, 3, 14);
    expect(settled(const ['2025/03/14']), [friday, friday]);
    expect(settled(const []), [null, null]);
    expect(
      settled(
        const ['2025/03/14', '2025/03/17'],
        days: const ['2025/03/12', '2025/03/12'],
      ),
      [null, null],
    );
  });

  test('one paid in part with money lent says so', () {
    DailyRow of(String kind) => (
      name: '示範永續高股息',
      kind: kind,
      shares: '1,000',
      price: '20',
      amount: '20,000',
      fee: '20',
      tax: '0',
      paid: '-20,020',
    );
    final found = read([
      [of('集買'), of('資買'), of('融資買進'), of('現沖買')],
    ])!;
    expect(found.trades.map((t) => t.credit), [false, true, true, false]);
  });

  test('a trade not whole is counted, not read', () {
    const noShares = (
      name: '示範永續高股息',
      kind: '集買',
      shares: '',
      price: '20.55',
      amount: '20,796',
      fee: '8',
      tax: '0',
      paid: '-20,804',
    );
    const noName = (
      name: '',
      kind: '集買',
      shares: '30',
      price: '40.10',
      amount: '1,203',
      fee: '1',
      tax: '0',
      paid: '-1,204',
    );
    const borrowed = (
      name: '測試精選高息',
      kind: '券賣',
      shares: '30',
      price: '40.10',
      amount: '1,203',
      fee: '1',
      tax: '3',
      paid: '1,199',
    );
    final found = read([
      [noShares, bought, noName, borrowed],
    ])!;
    expect(found.trades.map((t) => t.name), ['示範永續高股息']);
    expect(found.unread, 3);
  });

  test('a day with no trades is a statement all the same', () {
    final found = read(const [[]])!;
    expect(found.trades, isEmpty);
    expect(found.unread, 0);
  });
}
