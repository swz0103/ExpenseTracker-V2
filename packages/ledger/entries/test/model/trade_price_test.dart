import 'package:ledger_entries/model/entry.dart';
import 'package:test/test.dart';

/// A trade's price a share: kept where the amount, cut to the dollar, no
/// longer tells it, and only while it still makes that amount.
void main() {
  Entry trade({
    EntryType type = EntryType.buy,
    int shares = 3,
    int amount = 289,
    double? price = 96.35,
  }) => Entry(
    id: 't',
    date: DateTime.utc(2026, 10, 4),
    type: type,
    amount: amount,
    account: 'bank',
    holding: '2330',
    shares: shares,
    price: price,
  );

  test('a price the amount does not tell is kept, and is the price', () {
    // 289.05 was paid as 289, a third of which is 96.33.
    expect((trade().price, trade().sharePrice), (96.35, 96.35));
    final sale = trade(type: EntryType.sell);
    expect((sale.price, sale.sharePrice), (96.35, 96.35));
  });

  test('without one the amount over the shares is the price', () {
    final old = trade(price: null);
    expect((old.price, old.sharePrice), (null, 289 / 3));
    expect(trade(price: null, shares: 0).sharePrice, 0);
  });

  test('a price the amount tells is not kept besides', () {
    final whole = trade(shares: 1000, amount: 96350);
    expect((whole.price, whole.sharePrice), (null, 96.35));
  });

  test('an amount cut to the dollar, or rounded to it, is of the price', () {
    // 5 at 96.35 are 481.75: 481 as a broker writes it, 482 as the app.
    expect(trade(shares: 5, amount: 481).price, 96.35);
    expect(trade(shares: 5, amount: 482).price, 96.35);
    expect(trade(shares: 5, amount: 480).price, isNull);
    expect(trade(shares: 5, amount: 483).price, isNull);
    // A whole dollar off is another price: 97 of one share is not 96.
    expect(trade(shares: 1, amount: 96, price: 97).price, isNull);
    expect(trade(shares: 1, amount: 98, price: 97).price, isNull);
  });

  test('one left behind by a change of the shares or the amount is not', () {
    final moved = trade(shares: 4);
    expect((moved.price, moved.sharePrice), (null, 289 / 4));
  });

  test('only a buy or a sale has one', () {
    for (final type in EntryType.values) {
      expect(
        trade(type: type).price,
        type == EntryType.buy || type == EntryType.sell ? 96.35 : isNull,
        reason: type.name,
      );
    }
  });

  test('a price no one wrote, such as one worked back, is not kept', () {
    for (final odd in [289 / 3, 96.33333, 0.0, -96.35]) {
      expect(trade(price: odd).price, isNull, reason: '$odd');
    }
    for (final odd in [double.nan, double.infinity, 1e300]) {
      expect(trade(price: odd).price, isNull, reason: '$odd');
    }
    // Worked back from 3 shares, then 5 bought at it: no quote writes it.
    expect(trade(shares: 5, amount: 482, price: 289 / 3).price, isNull);
    const most = 999999999;
    expect(
      trade(shares: most, amount: most, price: most.toDouble()).price,
      isNull,
    );
    // An average of several fills is written to the ten-thousandth.
    expect(trade(price: 96.3571).price, 96.3571);
  });

  test('it stays through every change that leaves the amount', () {
    final e = trade();
    for (final same in [
      e.withId('z'),
      e.withAccount('cash'),
      e.withLinks(group: 'g'),
      e.inGroup('g'),
      e.withWorth(home: null, received: null),
    ]) {
      expect(same.price, 96.35);
    }
    expect(e.inGroup('g', amount: 100).price, isNull);
  });
}
