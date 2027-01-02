import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model.dart';

import '../support/fake_book.dart';

/// What the trades of 通知匣 count on of the book they are given, held here
/// of the one the tests use (the app's own:
/// test/app/ledger_heard_trades_test.dart).
void main() {
  TradesBook bookOf(List<Entry> entries) => FakeBook([], entries).trades;

  test('a stock is known by its very name, and its trades by its code', () {
    final book = bookOf([tradeWritten('a'), tradeWritten('b', holding: '2')]);
    expect((book.codeOf('台灣範例'), book.codeOf('台灣')), ('9901', null));
    expect([for (final e in book.tradesOf('9901')) e.id], ['a']);
  });

  test('a run of trades checks each after those before it, and writes '
      'none', () {
    final book = bookOf([]);
    final run = book.run();
    final sale = tradeWritten('sale', type: EntryType.sell);
    expect(run.holds(sale), isFalse);
    run.add(tradeWritten('buy'));
    expect(run.holds(sale), isTrue);
    run.add(sale);
    expect(run.holds(tradeWritten('more', type: EntryType.sell)), isFalse);
    expect(book.tradesOf('9901'), isEmpty);
    expect(book.run().holds(sale), isFalse);
  });
}
