import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/traded_price.dart';

/// What a trade's price reads as in the lists of trades
/// (`tradedPrice`): the one kept, or the one its amount tells.
void main() {
  test('a price kept is written as it was said, whatever the amount over '
      'the shares comes to', () {
    // 3 shares at 96.35 are 289.05, kept as 289: 96.33 a share.
    expect(tradedPrice(96.35, amount: 289, shares: 3), '96.35');
    expect(tradedPrice(120.5, amount: 361, shares: 3), '120.5');
    // An average of several fills, to the ten-thousandth.
    expect(tradedPrice(58.1234, amount: 174, shares: 3), '58.1234');
  });

  test('one not kept is the amount over the shares, to a cent', () {
    expect(tradedPrice(null, amount: 289, shares: 3), '96.33');
    expect(tradedPrice(null, amount: 60000, shares: 100), '600');
  });
}
