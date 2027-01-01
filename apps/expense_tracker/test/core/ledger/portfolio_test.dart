import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/portfolio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Replayed leniently, as a book just read is, a trade the
/// holdings cannot work in is left out and named, never thrown.
void main() {
  test('a stock bought before the book began, on an account left out of net '
      'worth, adds its worth today and nothing else', () {
    final ledger = demoLedger();
    final held = ledger.holdings.every.first;
    final today = ledger.today;
    final before = ledger.balanceService.netWorth(today);
    final balances = {
      for (final a in ledger.accounts.all)
        a.id: ledger.balanceService.balance(a.id),
    };
    ({int income, int expense}) month(DateTime d) => (
      income: ledger.reportService.income(d.year, d.month),
      expense: ledger.reportService.expense(d.year, d.month),
    );
    final bought = DateTime.utc(2024, 3, 5);
    final months = (month(today), month(bought));
    ledger.accountCommands.addAccount(
      const Account('past', '過往投資', AccountKind.bank, 0, inNetWorth: false),
    );
    ledger.entryCommands.add(
      Entry(
        id: 'past-buy',
        date: bought,
        type: EntryType.buy,
        amount: 50000,
        account: 'past',
        category: '',
        holding: held.code,
        shares: 100,
        fee: 71,
      ),
    );
    final after = ledger.balanceService.netWorth(today);
    // A hundred more shares at today's price, whatever they cost then.
    expect(after.invested - before.invested, (held.price * 100).round());
    expect(after.net - before.net, (held.price * 100).round());
    expect((after.saved, after.owed), (before.saved, before.owed));
    expect({
      for (final id in balances.keys) id: ledger.balanceService.balance(id),
    }, balances);
    expect((month(today), month(bought)), months);
  });

  Entry trade(String id, EntryType type, int shares, {int day = 1}) => Entry(
    id: id,
    date: DateTime.utc(2026, 9, day),
    type: type,
    amount: 6000,
    account: 'bank',
    category: '',
    holding: '2330',
    shares: shares,
  );

  final entries = [
    trade('buy', EntryType.buy, 10),
    trade('minus', EntryType.sell, -5, day: 2),
  ];

  test('a sale of fewer than no shares is left out as faulty', () {
    final read = Portfolio.replay(const [], entries, lenient: true);
    expect(read.faulty.keys, ['minus']);
    expect(read.faulty['minus'], isA<ArgumentError>());
    expect(read.leftOut, isEmpty);
    expect(read.holdings.single.shares, 10);
  });

  test('replayed strictly, it is thrown as before', () {
    expect(
      () => Portfolio.replay(const [], entries),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('a count kept on a day is scaled by the splits after it', () {
    final p = Portfolio.replay(const [], [
      trade('buy', EntryType.buy, 1000),
      Entry(
        id: 'split',
        date: DateTime.utc(2026, 9, 10),
        type: EntryType.dividend,
        amount: 0,
        account: 'bank',
        category: '',
        holding: '2330',
        shares: 19000,
        split: true,
      ),
    ]);
    // 1:20: 1000 held on Sep 5 are 1000 x 20000 / 1000 = 20000 today.
    expect(p.inTodaysShares('2330', DateTime.utc(2026, 9, 5), 1000), 20000);
    // On the split's own day the count is already today's.
    expect(p.inTodaysShares('2330', DateTime.utc(2026, 9, 10), 20000), 20000);
    expect(p.sharesOn('2330', DateTime.utc(2026, 9, 5)), 20000);
    // A close kept before the split may be far from the next.
    // 1:20, shares 1,000 to 20,000: multiplied by 20,000 / 1,000 = 20.
    expect(p.reshapedBy('2330', DateTime.utc(2026, 9, 9)), 20);
    expect(p.reshapedBy('2330', DateTime.utc(2026, 9, 10)), isNull);
    expect(p.reshapedBy('2330', null), 20);
    expect(p.reshapedBy('0050', null), isNull);
  });

  test('a reshape that leaves no share counts as once; the later ones '
      'still count', () {
    Entry reshape(String id, int shares, int day) => Entry(
      id: id,
      date: DateTime.utc(2026, 9, day),
      type: EntryType.dividend,
      amount: 0,
      account: 'bank',
      category: '',
      holding: '2330',
      shares: shares,
      split: shares > 0,
    );
    final p = Portfolio.replay(const [], [
      trade('buy', EntryType.buy, 5),
      // A reduction that takes all 5: 5 to 0, counted as once.
      reshape('cut', -5, 10),
      trade('again', EntryType.buy, 1000, day: 11),
      // 1:2, 1,000 to 2,000: x 2.
      reshape('split', 1000, 12),
    ]);
    // 1 (the cut) x 2000 / 1000 = 2, not 0 x 2 = 0.
    expect(p.reshapedBy('2330', DateTime.utc(2026, 9, 9)), 2);
  });

  test('a day\'s count as counted then, and in an earlier day\'s '
      'shares', () {
    Entry reshape(String id, int shares, int day, {bool split = false}) =>
        Entry(
          id: id,
          date: DateTime.utc(2026, 9, day),
          type: EntryType.dividend,
          amount: 0,
          account: 'bank',
          category: '',
          holding: '2330',
          shares: shares,
          split: split,
        );
    final p = Portfolio.replay(const [], [
      trade('buy', EntryType.buy, 1000),
      // 1-for-1 on 9/10: 2,000; a reduction to 500 on 9/20.
      reshape('split', 1000, 10, split: true),
      reshape('cut', -1500, 20),
    ]);
    expect(p.sharesCountedOn('2330', DateTime.utc(2026, 9, 5)), 1000);
    expect(p.sharesCountedOn('2330', DateTime.utc(2026, 9, 15)), 2000);
    expect(p.sharesCountedOn('2330', DateTime.utc(2026, 9, 25)), 500);
    expect(p.sharesCountedOn('0050', DateTime.utc(2026, 9, 25)), 0);
    // 500 on 9/25 in 9/5's shares: the cut undone, 500 x 2000 / 500 =
    // 2000, then the split, 2000 x 1000 / 2000 = 1000.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 25),
        500,
        DateTime.utc(2026, 9, 5),
      ),
      1000,
    );
    // In 9/10's shares only the cut is undone: 2,000.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 25),
        500,
        DateTime.utc(2026, 9, 10),
      ),
      2000,
    );
    // Nothing between: unchanged.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 25),
        500,
        DateTime.utc(2026, 9, 21),
      ),
      500,
    );
    // 9/5's close fetched on 9/12, after the split: a price of the
    // shares after it. Only the cut is undone: 500 x 2000 / 500 = 2,000.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 25),
        500,
        DateTime.utc(2026, 9, 5),
        fetchedOn: DateTime.utc(2026, 9, 12),
      ),
      2000,
    );
    // Counted on 9/7, before the split, against that close: the split
    // worked in, 1,000 x 2000 / 1000 = 2,000.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 7),
        1000,
        DateTime.utc(2026, 9, 5),
        fetchedOn: DateTime.utc(2026, 9, 12),
      ),
      2000,
    );
    // Fetched on the split's own day, before it took effect: a price of
    // the shares before, so the split is undone: 2,000 on 9/15 = 1,000.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 15),
        2000,
        DateTime.utc(2026, 9, 5),
        fetchedOn: DateTime.utc(2026, 9, 10),
      ),
      1000,
    );
    // Fetched after both: neither undone, 500.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 25),
        500,
        DateTime.utc(2026, 9, 5),
        fetchedOn: DateTime.utc(2026, 9, 26),
      ),
      500,
    );
  });

  test('a reduction to nothing is not undone', () {
    final p = Portfolio.replay(const [], [
      trade('buy', EntryType.buy, 10),
      Entry(
        id: 'gone',
        date: DateTime.utc(2026, 9, 5),
        type: EntryType.dividend,
        amount: 0,
        account: 'bank',
        category: '',
        holding: '2330',
        shares: -10,
      ),
      trade('again', EntryType.buy, 4, day: 9),
    ]);
    expect(p.sharesCountedOn('2330', DateTime.utc(2026, 9, 9)), 4);
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 9),
        4,
        DateTime.utc(2026, 9, 2),
      ),
      4,
    );
    // Nor worked forward through, for a close fetched after it:
    // the 10 held on 9/3 stay 10.
    expect(
      p.inSharesOf(
        '2330',
        DateTime.utc(2026, 9, 3),
        10,
        DateTime.utc(2026, 9, 2),
        fetchedOn: DateTime.utc(2026, 9, 8),
      ),
      10,
    );
  });

  test('spliced, a code twice among the starting positions is '
      'listed once, as the whole replay lists it', () {
    const start = [
      Holding('1101', '台泥', shares: 1000, price: 40, cost: 40000, change: 0),
      Holding('1101', '台泥', shares: 500, price: 40, cost: 18000, change: 0),
    ];
    final trade = Entry(
      id: 't',
      date: DateTime.utc(2026, 2, 1),
      type: EntryType.buy,
      amount: 5000,
      account: 'bank',
      holding: '1102',
      shares: 10,
    );
    final whole = Portfolio.replay(start, [trade]);
    final spliced = Portfolio.spliced(
      Portfolio.replay(start, const []),
      Portfolio.replay(const [], [trade]),
      {'1102'},
      start,
      (a, b) => a.date.compareTo(b.date),
    );
    String said(Portfolio p) =>
        [for (final h in p.every) '${h.code}:${h.shares}:${h.cost}'].join(',');
    expect(said(spliced), said(whole));
    expect(said(whole), '1101:500:18000,1102:10:5000');
  });
}
