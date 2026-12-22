import 'package:domain/investments.dart' show Holding;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/holding_shares.dart';

void main() {
  /// Holdings worth [values], coded 1, 2, 3… in that order.
  List<Holding> worth(List<int> values) => [
    for (final (i, value) in values.indexed)
      Holding(
        '${i + 1}',
        '第${i + 1}檔',
        shares: 1,
        price: value.toDouble(),
        cost: 0,
        change: 0,
      ),
  ];

  test('up to five stocks are a part each, the largest first', () {
    expect(holdingShares(worth([10, 50, 30, 20, 40])), [
      (code: '2', value: 50, count: 1),
      (code: '5', value: 40, count: 1),
      (code: '3', value: 30, count: 1),
      (code: '4', value: 20, count: 1),
      (code: '1', value: 10, count: 1),
    ]);
  });

  test('more than five: the largest four, and the others as one', () {
    final shares = holdingShares(worth([10, 50, 30, 20, 40, 60, 5]));
    expect(shares, [
      (code: '6', value: 60, count: 1),
      (code: '2', value: 50, count: 1),
      (code: '5', value: 40, count: 1),
      (code: '3', value: 30, count: 1),
      (code: null, value: 35, count: 3),
    ]);
    expect(shares, hasLength(mostShares));
  });

  test('a stock worth nothing is no part of it', () {
    expect(holdingShares(worth([0, 7])), [(code: '2', value: 7, count: 1)]);
    expect(holdingShares(const []), isEmpty);
  });
}
