import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/model/past_trades.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart';

void main() {
  test('過往投資 answers through the interface: what was written, what is '
      'held of it, and a change taken back', () {
    final book = FakeInvestments(
      holdings: const [
        Holding('2330', '台積電', shares: 15, price: 1, cost: 1, change: 0),
      ],
      entries: [],
    );
    final PastTrades trades = book.past;
    expect(trades.written, isEmpty);
    final undo = trades.keep([
      past('a', shares: 100, amount: 14000, day: DateTime.utc(2024, 1, 5)),
      past('u', code: '2330', shares: 10),
    ]);
    expect([for (final e in trades.written) e.id], unorderedEquals(['a', 'u']));
    expect(trades.sharesOf('2330'), 10);
    undo();
    expect(trades.written, isEmpty);
  });
}
