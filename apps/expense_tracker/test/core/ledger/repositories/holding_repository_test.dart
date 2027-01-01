import 'package:domain/investments.dart' show worthBefore;
import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/repositories/entry_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/holding_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const _tsmc = Holding(
  '2330',
  '台積電',
  shares: 0,
  price: 1000,
  cost: 0,
  change: 0,
);

Entry _trade(String id, EntryType type, int day, int shares, int amount) =>
    Entry(
      id: id,
      date: DateTime.utc(2026, 9, day),
      type: type,
      amount: amount,
      account: 'bank',
      holding: '2330',
      shares: shares,
    );

/// The day the holdings are read on: after every trade below but those
/// an old book dated later.
final _today = DateTime.utc(2026, 9, 10);

void main() {
  final buy = _trade('buy', EntryType.buy, 1, 10, 9000);
  final sell = _trade('sell', EntryType.sell, 3, 4, 4400);

  group('trades an old book dated after today', () {
    final later = _trade('later', EntryType.buy, 20, 5, 5000);

    test('one joins the holdings on its day, not before', () {
      final holdings = HoldingRepository([_tsmc], moveOf: (_) => null)
        ..replay([buy, sell, later], today: _today);
      // On 9/10: 10 − 4 = 6; the purchase of 9/20 is 預定.
      expect(holdings.byCode('2330')?.shares, 6);
      holdings.replay([buy, sell, later], today: DateTime.utc(2026, 9, 20));
      // On 9/20: 6 + 5 = 11.
      expect(holdings.byCode('2330')?.shares, 11);
    });

    test('a book whose later sale would be short is still refused', () {
      final holdings = HoldingRepository([_tsmc], moveOf: (_) => null)
        ..replay([buy, sell], today: _today);
      // A sale of 7 on 9/25: 10 − 4 − 7 = −1, short though not yet due.
      final short = _trade('short', EntryType.sell, 25, 7, 7700);
      expect(
        () => holdings.replay([buy, sell, short], today: _today),
        throwsStateError,
      );
      expect(holdings.byCode('2330')?.shares, 6);
      // Lenient, as for a book just read, it is left out and nothing
      // throws.
      holdings.replay([buy, sell, short], today: _today, lenient: true);
      expect(holdings.byCode('2330')?.shares, 6);
    });
  });

  HoldingRepository make({Map<String, double> moves = const {}}) =>
      HoldingRepository([_tsmc], moveOf: (code) => moves[code])
        ..replay([buy, sell], today: _today);

  test('holdings are read only after a replay', () {
    final holdings = HoldingRepository([_tsmc], moveOf: (_) => null);
    expect(() => holdings.all, throwsStateError);
    holdings.replay(const [], today: _today);
    // A stock quoted but not held is not one of the holdings.
    expect(holdings.all, isEmpty);
    expect(holdings.hasQuote('2330'), isTrue);
  });

  test('the trades are replayed over the starting positions', () {
    final holdings = make();
    expect(holdings.byCode('2330')?.shares, 6);
    expect(holdings.byCode('0050'), isNull);
    expect(holdings.sharesOn('2330', DateTime.utc(2026, 9, 2)), 10);
    expect(holdings.sharesOn('2330', DateTime.utc(2026, 9, 3)), 6);
    expect(holdings.lotsOf('2330').fold(0, (n, l) => n + l.shares), 6);
  });

  test('a stock sold to the last share is sold out, not held', () {
    final holdings = HoldingRepository([_tsmc], moveOf: (_) => null)
      // 10 bought, 4 then 6 sold: 0 left, with a realised gain.
      ..replay([
        buy,
        sell,
        _trade('rest', EntryType.sell, 5, 6, 6600),
      ], today: _today);
    expect(holdings.all.map((h) => h.code), ['2330']);
    expect(holdings.held, isEmpty);
    expect(holdings.soldOut.map((h) => h.code), ['2330']);
    expect(make().held.map((h) => h.code), ['2330']);
    expect(make().soldOut, isEmpty);
  });

  test('a stock sold out with nothing gained is still found to value '
      'the days it was held', () {
    final holdings = HoldingRepository([_tsmc], moveOf: (_) => null)
      // 10 bought at 900, all sold at 900 again: nothing realised (the
      // sale's 9000 less the lot's 9000), so the holdings list it not.
      ..replay([
        buy,
        _trade('all', EntryType.sell, 5, 10, 9000),
      ], today: _today);
    expect(holdings.all, isEmpty);
    expect(holdings.everByCode('2330')?.price, 1000);
    expect(holdings.everByCode('0050'), isNull);
    // No split since: a day's count is today's.
    expect(holdings.inTodaysShares('2330', DateTime.utc(2026, 9, 2), 10), 10);
  });

  test("the day's change follows the shares held", () {
    final holdings = make(moves: {'2330': 2.5});
    expect(holdings.byCode('2330')?.change, 15);
  });

  test('shares bought after the quote day are not in its change', () {
    // The close is Friday 9/4's; 10 more shares are bought Monday 9/7.
    final monday = _trade('monday', EntryType.buy, 7, 10, 10000);
    final holdings = HoldingRepository(
      [_tsmc],
      moveOf: (_) => 2.5,
      quoteDayOf: (_) => DateTime.utc(2026, 9, 4),
    )..replay([buy, sell, monday], today: _today);
    expect(holdings.byCode('2330')?.shares, 16);
    // 6 shares held at the end of 9/4 × 2.5 = 15, not 16 × 2.5 = 40.
    expect(holdings.byCode('2330')?.change, 15);
    expect(holdings.dayChange, 15);
  });

  test('a stock with a fetched close has a quote; another does not', () {
    final holdings = make();
    expect(holdings.hasQuote('2330'), isTrue);
    expect(holdings.hasQuote('0050'), isFalse);
  });

  test('an oversold replay throws and leaves the holdings as they were', () {
    final holdings = make();
    final oversold = _trade('more', EntryType.sell, 4, 7, 7700);
    expect(
      () => holdings.replay([buy, sell, oversold], today: _today),
      throwsStateError,
    );
    expect(holdings.byCode('2330')?.shares, 6);
  });

  test('a lenient replay leaves the oversold trade out', () {
    final holdings = make();
    final oversold = _trade('more', EntryType.sell, 4, 7, 7700);
    holdings.replay([buy, sell, oversold], today: _today, lenient: true);
    expect(holdings.byCode('2330')?.shares, 6);
  });

  test('whether a book of trades holds is told without changing anything', () {
    final holdings = make();
    expect(holdings.holdsWith([buy, sell]), isTrue);
    expect(holdings.holdsWith([sell]), isFalse);
    expect(holdings.byCode('2330')?.shares, 6);
  });

  test('a list never changed is answered once, again once the book is '
      'read anew or the starting positions change', () {
    final kept = List<Entry>.unmodifiable([sell]);
    final holdings = HoldingRepository(const [], moveOf: (_) => null)
      ..replay(const [], today: _today);
    // 4 sold of none held.
    expect(holdings.holdsWithKept(kept), isFalse);
    expect(holdings.holdsWithKept(kept), isFalse);
    // Read as an old book's, the short sale is left out and kept so.
    holdings.replay(kept, today: _today, lenient: true);
    expect(holdings.holdsWithKept(kept), isTrue);
    final fresh = HoldingRepository(const [], moveOf: (_) => null)
      ..replay(const [], today: _today);
    expect(fresh.holdsWithKept(kept), isFalse);
    // 10 held from the start: 4 sold of them hold.
    fresh.replaceStart([
      const Holding(
        '2330',
        '台積電',
        shares: 10,
        price: 1000,
        cost: 9000,
        change: 0,
      ),
    ]);
    expect(fresh.holdsWithKept(kept), isTrue);
  });

  test('a list handed out stays as it was after another replay', () {
    final holdings = make();
    final before = holdings.all;
    holdings.replay([buy], today: _today);
    expect(before.single.shares, 6);
    expect(holdings.all.single.shares, 10);
    expect(() => holdings.all.add(_tsmc), throwsUnsupportedError);
  });

  group('the totals count every stock as the investments hero shows it', () {
    test('a reduction that took the last shares leaves no cost held: the '
        'rest of the cost is realised as lost', () {
      final holdings = HoldingRepository([_tsmc], moveOf: (_) => null)
        ..replay([
          _trade('b', EntryType.buy, 1, 1000, 100000),
          _trade('s', EntryType.sell, 2, 500, 70000),
          _trade('r', EntryType.dividend, 3, -500, 10000),
        ], today: _today);
      // No cost left on no shares.
      expect(holdings.everByCode('2330')?.cost, 0);
      expect(holdings.marketValue, 0);
      expect(holdings.costBasis, 0);
      // 70,000 − 50,000 = +20,000 sold; 10,000 back on 50,000 = −40,000
      // when the shares went: −20,000.
      expect(holdings.realizedGain, -20000);
    });

    test('a stock sold at its cost still counts its dividends and is '
        'listed', () {
      final holdings = HoldingRepository([_tsmc], moveOf: (_) => null)
        ..replay([
          _trade('b', EntryType.buy, 1, 1000, 100000),
          _trade('d', EntryType.dividend, 2, 0, 5000),
          _trade('s', EntryType.sell, 3, 1000, 100000),
        ], today: _today);
      expect(holdings.realizedGain, 0);
      expect(holdings.dividends, 5000);
      expect(holdings.soldOut.single.code, '2330');
      expect(holdings.soldOut.single.made, 5000);
    });

    test('a reduction to nothing with nothing realised still counts', () {
      final holdings =
          HoldingRepository([
            _tsmc.copyWith(shares: 1000, cost: 500000),
          ], moveOf: (_) => null)..replay([
            _trade('r', EntryType.dividend, 3, -1000, 300000),
          ], today: _today);
      // 300,000 back on 500,000: −200,000 realised when the shares went.
      expect(holdings.everByCode('2330')?.realized, -200000);
      expect(holdings.realizedGain, -200000);
      expect(holdings.costBasis, 0);
    });
  });

  test('shares that come back after a reduction to nothing carry none of '
      'the old cost', () {
    // BBB: 1,000 shares at 18,000; a reduction of all of them returns
    // 14,000 on 6/23; a stock dividend gives 34 shares on 9/30.
    final holdings =
        HoldingRepository([
          const Holding(
            'BBB',
            'BBB',
            shares: 1000,
            price: 21.4,
            cost: 18000,
            change: 0,
          ),
        ], moveOf: (_) => null)..replay([
          Entry(
            id: 'r',
            date: DateTime.utc(2026, 6, 23),
            type: EntryType.dividend,
            amount: 14000,
            account: 'bank',
            holding: 'BBB',
            shares: -1000,
          ),
          Entry(
            id: 's',
            date: DateTime.utc(2026, 9, 30),
            type: EntryType.dividend,
            amount: 0,
            account: 'bank',
            holding: 'BBB',
            shares: 34,
          ),
        ], today: DateTime.utc(2026, 12, 1));
    final bbb = holdings.byCode('BBB')!;
    expect((bbb.shares, bbb.cost), (34, 0));
    // 14,000 − 18,000: the June loss, realised (it said 0, and 成本 4,000
    // on the 34 shares).
    expect(bbb.realized, -4000);
    expect(holdings.costBasis, 0);
    expect(holdings.realizedGain, -4000);
    // The lots add up to the holding.
    final lots = holdings.lotsOf('BBB');
    expect(lots.fold(0, (sum, l) => sum + l.shares), 34);
    expect(lots.fold(0, (sum, l) => sum + l.cost), 0);
  });

  test('new starting positions count after the next replay', () {
    final holdings = make();
    holdings.replaceStart([_tsmc.copyWith(shares: 5, cost: 4000)]);
    expect(holdings.start.single.shares, 5);
    holdings.replay([buy, sell], today: _today);
    expect(holdings.byCode('2330')?.shares, 11);
  });

  test('a code twice among the starting positions is kept once, '
      'the last, spliced or replayed whole', () {
    final today = DateTime.utc(2026, 9, 1);
    const start = [
      Holding('1101', '台泥', shares: 1000, price: 40, cost: 40000, change: 0),
      Holding('1102', '亞泥', shares: 0, price: 50, cost: 0, change: 0),
      Holding('1101', '台泥', shares: 500, price: 40, cost: 18000, change: 0),
    ];
    Entry buy(String id, int month) => Entry(
      id: id,
      date: DateTime.utc(2026, month, 1),
      type: EntryType.buy,
      amount: 5000,
      account: 'bank',
      holding: '1102',
      shares: 10,
    );
    final entries = EntryRepository([buy('a', 2)]);
    HoldingRepository make() =>
        HoldingRepository(start, moveOf: (_) => null)
          ..replay(entries.all, today: today, lenient: true);
    // Followed from a whole replay, then a trade of another stock spliced.
    final kept = make()..replayChanged(entries, today: today);
    entries.add(buy('b', 3));
    kept.replayChanged(entries, today: today);
    final whole = make()..replay(entries.all, today: today);
    String said(HoldingRepository h) =>
        '${[for (final x in h.every) '${x.code}:${x.shares}'].join(',')} '
        'cost ${h.costBasis}';
    expect(said(kept), '1101:500,1102:20 cost 28000');
    expect(said(whole), said(kept));
    expect([for (final h in kept.start) h.code], ['1101', '1102']);
    kept.replaceStart([...start, start.first]);
    expect(kept.start.map((h) => h.shares), [1000, 0]);
  });

  test('shares bought after the quote day leave a share its move and the '
      "day's percent", () {
    // 6 shares up 2.5 to 1,000 on Friday, then 10 more on Monday.
    final monday = _trade('monday', EntryType.buy, 7, 10, 10000);
    HoldingRepository of(List<Entry> trades) => HoldingRepository(
      [_tsmc],
      moveOf: (_) => 2.5,
      quoteDayOf: (_) => DateTime.utc(2026, 9, 4),
    )..replay(trades, today: _today);
    for (final trades in [
      [buy, sell],
      [buy, sell, monday],
    ]) {
      final held = of(trades).byCode('2330')!;
      // 6 × 1,000 less the 15 it rose: 5,985 before, however many now.
      expect((held.move, held.change, held.before), (2.5, 15, 5985));
    }
    expect(worthBefore(of([buy, sell, monday]).all), 5985);
  });

  group('a price of a day since the shares changed is not changed again', () {
    Entry change(int shares, {int amount = 0, bool split = false}) => Entry(
      id: 'change',
      date: DateTime.utc(2026, 9, 7),
      type: EntryType.dividend,
      amount: amount,
      account: 'bank',
      holding: '2330',
      shares: shares,
      split: split,
    );
    Holding held(Entry change, {DateTime? quoted}) => (HoldingRepository(
      [_tsmc],
      moveOf: (_) => null,
      quoteDayOf: (_) => quoted,
    )..replay([buy, change], today: _today)).byCode('2330')!;
    final before = DateTime.utc(2026, 9, 4);
    final since = DateTime.utc(2026, 9, 7);

    test('a split of one for four', () {
      // 40 shares at the 1,000 quoted since; at 250 when quoted before it.
      final split = change(30, split: true);
      final after = held(split, quoted: since);
      expect((after.shares, after.price, after.value), (40, 1000, 40000));
      expect(held(split, quoted: before).price, 250);
      // With no day known, the price is taken for one before.
      expect(held(split).price, 250);
    });

    test('a reduction that gives 2,000 back', () {
      // 10 shares at 1,000 less the 2,000 given back, over the 5 left.
      final reduced = change(-5, amount: 2000);
      expect(held(reduced, quoted: since).price, 1000);
      expect(held(reduced, quoted: before).price, 1600);
    });

    test('a stock never quoted keeps its first price, in the shares '
        'since', () {
      // Bought at 900 a share, split one for four: 225.
      final holdings = HoldingRepository(
        const [],
        moveOf: (_) => null,
        // The latest day of any quote stands in for one not known.
        quoteDayOf: (_) => since,
      )..replay([buy, change(30, split: true)], today: _today);
      expect(holdings.byCode('2330')!.price, 225);
    });

    test('whichever way the holdings are worked out again', () {
      final split = change(30, split: true);
      final entries = EntryRepository([buy, split]);
      HoldingRepository of() => HoldingRepository(
        [_tsmc],
        moveOf: (_) => null,
        quoteDayOf: (_) => since,
      );
      double price(HoldingRepository h) => h.byCode('2330')!.price;
      expect(
        price(of()..replay([buy, split], today: _today, lenient: true)),
        1000,
      );
      final followed = of()..replayChanged(entries, today: _today);
      entries.add(_trade('more', EntryType.buy, 8, 1, 900));
      followed.replayChanged(entries, today: _today);
      expect(price(followed), 1000);
      final turned = of()
        ..replayChanged(entries, today: DateTime.utc(2026, 9, 6))
        ..turnDay(entries, today: _today);
      expect(price(turned), 1000);
    });
  });

  test("a split booked after the quote day keeps the day's change", () {
    final split = Entry(
      id: 'split',
      date: DateTime.utc(2026, 9, 7),
      type: EntryType.dividend,
      amount: 0,
      account: 'bank',
      holding: '2330',
      shares: 30,
      split: true,
    );
    final holdings = HoldingRepository(
      [_tsmc],
      moveOf: (_) => 2.0,
      quoteDayOf: (_) => DateTime.utc(2026, 9, 4),
    )..replay([buy, split], today: _today);
    final held = holdings.byCode('2330')!;
    // 10 shares up 2 are 20, not 40 × 2 = 80; each of the 40 rose 0.5 to
    // 250.
    expect((held.shares, held.price), (40, 250.0));
    expect((held.change, held.move, held.before), (20, 0.5, 9980));
  });
}
