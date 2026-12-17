import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/model/trade_reads.dart';

import '../support/fake_investments.dart';

void main() {
  test("a stock's trades in book order, and newest first", () {
    final TradeReads book = FakeInvestments(
      entries: [
        trade('a', EntryType.buy, DateTime.utc(2026, 3), 1, shares: 1),
        trade('x', EntryType.buy, DateTime.utc(2026, 4), 1, code: '0050'),
        trade('b', EntryType.sell, DateTime.utc(2026, 5), 1, shares: 1),
      ],
    );
    expect([for (final e in book.tradesInBookOrder('2330')) e.id], ['a', 'b']);
    expect([for (final e in book.tradesOf('2330')) e.id], ['b', 'a']);
    expect(book.holding('2330'), isNull);
  });
}
