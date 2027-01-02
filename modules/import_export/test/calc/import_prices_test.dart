import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import '../support/fake_book.dart';

// What a share was traded at (成交價): written only where the book keeps it
// besides the amount, and read back for the trade of its line.

Entry _trade(
  String id, {
  EntryType type = EntryType.buy,
  int shares = 3,
  int amount = 289,
  double? price,
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, 1),
  type: type,
  amount: amount,
  account: 'broker',
  category: investmentCategory,
  holding: '9999',
  shares: shares,
  fee: 1,
  price: price,
);

String _export(List<Entry> entries) => toCsv(FakeBook().account, entries);

Import _read(String text, [FakeBook? book]) =>
    importCsv(book ?? FakeBook(), text, fallback: 'cash');

/// A line for each of [rows], trades of 3 shares for 289 unless it says
/// otherwise: 96.35 each, cut to the dollar.
String _priced(List<String> rows) => [
  '日期,類型,金額,帳戶,代號,股數,成交價',
  for (final row in rows) '2026-10-01,$row',
  '',
].join('\n');

/// The header of a file written before the column, and a trade in it.
const _before =
    '日期,類型,金額,帳戶,轉入帳戶,分類,商家,標籤,備註,代號,股數,手續費,稅,分期,'
    '轉入金額,台幣金額,成本算法,當沖,標記,編號,退款對象,群組,定期,帳戶編號,轉入帳戶編號';
String _row(String kind, int amount, int shares, String id) =>
    '2026-10-01,$kind,$amount,證券,,投資,,,,9999,$shares,1,,,,,,,,$id,,,,broker,';

void main() {
  test('a book that keeps no price writes the file it wrote before', () {
    final text = _export([
      _trade('a'),
      // What the amount over the shares tells is not kept besides.
      _trade('b', shares: 2, amount: 200, price: 100),
    ]);
    expect(
      text,
      '\u{FEFF}$_before\r\n'
      '${_row('買進', 289, 3, 'a')}\r\n'
      '${_row('買進', 200, 2, 'b')}\r\n',
    );
  });

  test('a file written before reads as it did, its trades with no price of '
      'their own and nothing to say of them', () {
    final found = _read('$_before\n${_row('買進', 289, 3, 'a')}\n');
    expect(found.problems, isEmpty);
    expect(found.unpriced, isEmpty);
    final read = found.entries.single;
    expect((read.id, read.amount, read.shares), ('a', 289, 3));
    expect((read.price, read.sharePrice), (null, 289 / 3));
  });

  test('a price kept is the last column of the file, and comes back with its '
      'trade: read into an empty book, it is written as it was', () {
    final text = _export([
      _trade('a', price: 96.35),
      _trade('b', shares: 2, amount: 200),
      _trade('c', type: EntryType.sell, price: 96.3571),
    ]);
    expect(
      text,
      '\u{FEFF}$_before,成交價\r\n'
      '${_row('買進', 289, 3, 'a')},96.35\r\n'
      '${_row('買進', 200, 2, 'b')},\r\n'
      '${_row('賣出', 289, 3, 'c')},96.3571\r\n',
    );
    final found = _read(text);
    expect(found.problems, isEmpty);
    expect(found.unpriced, isEmpty);
    expect([for (final e in found.entries) e.price], [96.35, null, 96.3571]);
    expect(_export(found.entries), text);
  });

  test('a price that does not make the amount is left out and told of, the '
      'trade as the file has it', () {
    final found = _read(
      _priced([
        '買進,289,證券,9999,3,96.35',
        '買進,289,證券,9999,3,97.35',
        '賣出,289,證券,9999,3,-96.35',
      ]),
    );
    expect(found.problems, isEmpty);
    expect(
      [for (final e in found.entries) (e.amount, e.shares, e.price)],
      [(289, 3, 96.35), (289, 3, null), (289, 3, null)],
    );
    final [fits, off, below] = [for (final e in found.entries) e.id];
    expect(found.unpriced, {off, below});
    // Said of the lines left in alone, and whichever way others are read.
    expect(found.only({0, 1}).unpriced, {off});
    expect(found.only({0}).unpriced, isEmpty);
    expect(found.readOtherWay({fits}).unpriced, {off, below});
  });

  test('one the amount over the shares tells is not kept besides, and there '
      'is nothing to tell', () {
    final found = _read(
      _priced([
        '買進,"120,000",證券,9999,100,"1,200"',
        '買進,289,證券,9999,3,96.3333',
        '買進,289,證券,9999,3,96.33333',
        '買進,289,證券,9999,3,',
        '買進,289,證券,9999,3,0',
      ]),
    );
    expect(found.problems, isEmpty);
    expect([for (final e in found.entries) ?e.price], isEmpty);
    expect(found.entries, hasLength(5));
    expect(found.unpriced, isEmpty);
  });

  test('a price that is no number leaves its line out, on a trade alone', () {
    final found = _read(
      _priced([
        '買進,289,證券,9999,3,市價',
        '賣出,289,證券,9999,3,"96,35"',
        '股息,500,證券,9999,,市價',
        '支出,120,現金,,,市價',
        '配股,0,證券,9999,5,96.35',
      ]),
    );
    expect(found.problems, ['第 2 行：成交價看不懂', '第 3 行：成交價看不懂']);
    expect(
      [for (final e in found.entries) (e.type, e.price)],
      [
        (EntryType.dividend, null),
        (EntryType.expense, null),
        (EntryType.dividend, null),
      ],
    );
    expect(found.unpriced, isEmpty);
  });

  test('a trade of the book is the same with its price or without', () {
    final priced = _priced(['買進,289,證券,9999,3,96.35']);
    final plain = _priced(['買進,289,證券,9999,3,']);
    for (final (held, text) in [(null, priced), (96.35, plain)]) {
      final book = FakeBook(entries: [_trade('a', price: held)]);
      final found = _read(text, book);
      expect(found.entries, isEmpty, reason: text);
      expect(found.skipped, 1, reason: text);
      expect(found.unpriced, isEmpty);
    }
    // And the one of its 編號, whatever its price.
    final book = FakeBook(entries: [_trade('a')]);
    expect(_read(_export([_trade('a', price: 96.35)]), book).entries, isEmpty);
  });
}
