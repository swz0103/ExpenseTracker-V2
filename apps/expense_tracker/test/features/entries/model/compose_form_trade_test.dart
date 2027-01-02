import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/seeded_book.dart' as seeded;

/// Every entry before the one being written, every stock's: what the sale
/// form replayed before it read one stock's trades alone.
List<Entry> _everyTradeBefore(ComposeForm form) {
  final ledger = form.ledger;
  final changed = form.editing;
  final before = <Entry>[];
  var past = false;
  for (final e in countedOn(ledger.entries.all, ledger.today)) {
    if (changed != null && e.id == changed.id) {
      past = true;
      continue;
    }
    if (e.date.isAfter(form.date)) continue;
    if (past && changed!.date == form.date && e.date == form.date) continue;
    before.add(e);
  }
  return before;
}

/// For each sale in [ledger], opened in the form, and for each method and
/// a share count about it: the cost from the stock's own trades and from
/// every trade of the book. Returns how many were compared.
int _compareSales(Ledger ledger) {
  var compared = 0;
  final sales = [
    for (final e in ledger.entries.all)
      if (e.type == EntryType.sell && e.holding != null) e,
  ];
  for (final sale in sales) {
    final form = ComposeForm(ledger, type: EntryType.sell, editing: sale);
    for (final average in [false, true]) {
      for (final shares in {sale.shares, sale.shares ~/ 2, sale.shares + 1}) {
        form
          ..average = average
          ..setShares(shares);
        final everything = ledger.holdings.saleCostWith(
          _everyTradeBefore(form),
          sale.holding!,
          shares,
          average: average,
        );
        expect(
          form.saleCost,
          everything,
          reason: '${sale.id} ${sale.holding} $shares average: $average',
        );
        compared++;
      }
    }
    // The same sale turned to another stock: the entry being changed is
    // not among that stock's trades.
    final other = sales.firstWhere(
      (e) => e.holding != sale.holding,
      orElse: () => sale,
    );
    if (other.holding != sale.holding) {
      form
        ..holding = other.holding
        ..average = false
        ..setShares(other.shares);
      expect(
        form.saleCost,
        ledger.holdings.saleCostWith(
          _everyTradeBefore(form),
          other.holding!,
          other.shares,
        ),
        reason: '${sale.id} turned to ${other.holding}',
      );
      compared++;
    }
  }
  return compared;
}

/// Two stocks traded on the same days, each sold more than once, one
/// with shares paid out (配股) between its sales.
Ledger _twoStocks() {
  Entry trade(
    String id,
    int month,
    EntryType type,
    String code,
    int amount,
    int shares,
  ) => entryOf(
    id,
    day(2026, month, 5),
    type,
    amount,
    'bank',
    holding: code,
    shares: shares,
    fee: type == EntryType.dividend ? 0 : 20,
  );
  return ledgerOf(
    today: day(2026, 9, 1),
    accounts: const [Account('bank', '銀行', AccountKind.bank, 9000000)],
    entries: [
      trade('a1', 1, EntryType.buy, '2330', 100000, 1000),
      trade('b1', 1, EntryType.buy, '0050', 50000, 1000),
      trade('a2', 2, EntryType.buy, '2330', 130000, 1000),
      trade('b2', 2, EntryType.sell, '0050', 30000, 500),
      trade('a3', 3, EntryType.sell, '2330', 90000, 700),
      // 500 shares of 0050 paid out, at no cost.
      trade('bs', 4, EntryType.dividend, '0050', 0, 500),
      trade('b3', 5, EntryType.sell, '0050', 25000, 600),
      trade('a4', 6, EntryType.sell, '2330', 150000, 1000),
      trade('b4', 6, EntryType.buy, '0050', 40000, 800),
      trade('b5', 7, EntryType.sell, '0050', 20000, 300),
    ],
  );
}

void main() {
  test("a sale costs the same from its stock's trades as from all of "
      'them: two stocks traded on the same days', () {
    // a3, a4, b2, b3, b5: five sales, two methods, up to three share
    // counts each.
    expect(_compareSales(_twoStocks()), greaterThanOrEqualTo(20));
  });

  test('… forty random books with trades, splits and reductions', () {
    var compared = 0;
    for (var seed = 1; seed <= 40; seed++) {
      compared += _compareSales(seeded.generate(seed, 160).ledger);
    }
    // Enough sales to stand for the rule, not a lucky few.
    expect(compared, greaterThan(100));
  });

  test('the cost is kept until what it rests on changes', () {
    final ledger = _twoStocks();
    final sale = ledger.entries.byId('a4')!;
    final form = ComposeForm(ledger, type: EntryType.sell, editing: sale);
    // First in, first out: 300 shares left of the 100,020 lot (30,006)
    // and 700 of the 130,020 lot (91,014): 30006 + 91014 = 121020.
    expect(form.saleCost, 121020);
    form.note = 'x';
    expect(form.saleCost, 121020);
    // 1,300 shares, all that was held then: 100020 x 300/1000 + 130020.
    form.setShares(1300);
    expect(form.saleCost, 160026);
    form.setShares(1301);
    expect(form.saleCost, isNull);
    form.setShares(1000);
    expect(form.saleCost, 121020);
  });

  group('what a trade is held against', () {
    late Ledger book;
    late ComposeForm form;
    setUp(() {
      book = demoLedger();
      form = ComposeForm(book, type: EntryType.sell)..holding = '0050';
    });

    test('the shares held on the day, its own left out when changed', () {
      expect(form.heldShares, 3000);
      form.holding = '9999';
      expect(form.heldShares, isNull, reason: 'none are held');

      // 60 on 2025-03-12, 40 more on 2025-08-05.
      final buy = book.entries.all.lastWhere(
        (e) => e.type == EntryType.buy && e.holding == '2330',
      );
      final before = ComposeForm(book, type: EntryType.sell)
        ..holding = '2330'
        ..date = buy.date;
      final changing = ComposeForm(book, type: buy.type, editing: buy);
      expect(changing.heldShares, before.heldShares! - buy.shares);
    });

    test('a price a fifth from the close is asked about, near it is not', () {
      expect(form.closeNear, 58.2);
      form
        ..setShares(1000)
        ..setPrice(58);
      expect(form.priceFarFromClose, isFalse);
      expect(form.warning, isNull);
      form.setPrice(29.1);
      expect(form.priceFarFromClose, isTrue);
      expect(form.warning, contains('收盤 58.2'));
      form.setPrice(0);
      expect(form.priceFarFromClose, isFalse, reason: 'not typed yet');
      // The close is of another time: nothing to hold it against.
      form
        ..setPrice(29.1)
        ..date = DateTime.utc(2026, 3, 2);
      expect(form.closeNear, isNull);
      expect(form.priceFarFromClose, isFalse);
    });

    test('shares from what the company says', () {
      form.changeTrade(EntryType.dividend);
      expect(form.sharesFromRate(4), 0);
      form.setShareChange(ShareChange.split);
      expect(form.sharesFromRate(4), 9000);
      form.setShareChange(ShareChange.stockDividend);
      expect(form.sharesFromRate(50), 150);
      expect(form.sharesFromRate(0.5), 1, reason: '1.5: a part is cash');
      form.setShareChange(ShareChange.capitalReduction);
      expect(form.sharesFromRate(600), 1200);
      form.holding = '9999';
      expect(form.sharesFromRate(600), 0);
    });
  });

  test("a split opened from the holding's page is kept as it came", () {
    final ledger = demoLedger();
    final form = ComposeForm(
      ledger,
      type: EntryType.dividend,
      draft: Entry(
        id: '',
        date: DateTime.utc(2026, 8, 9),
        type: EntryType.dividend,
        amount: 0,
        account: ledger.accounts.all.first.id,
        category: '',
        holding: '2330',
        shares: 300,
        split: true,
      ),
    );
    expect(form.shareChangeKind, ShareChange.split);
    expect(form.problem, isNull);
    final made = form.build();
    expect(
      (made.holding, made.split, made.shares, made.amount, made.tax),
      ('2330', true, 300, 0, 0),
    );
    expect(made.date, DateTime.utc(2026, 8, 9));
  });

  group('當沖', () {
    // 1,000 shares of 2330 and of 0050 bought on 3/5, and 2,000 of 2330
    // held from before.
    Entry bought(String id, int month, String code, int shares) => entryOf(
      id,
      day(2026, month, 5),
      EntryType.buy,
      100 * shares,
      'bank',
      holding: code,
      shares: shares,
    );
    Ledger book([List<Entry> more = const []]) => ledgerOf(
      today: day(2026, 9, 1),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 9000000)],
      entries: [
        bought('a', 1, '2330', 2000),
        bought('b', 3, '2330', 1000),
        bought('c', 3, '0050', 1000),
        ...more,
      ],
    );
    ComposeForm sale(Ledger ledger, {int month = 3, String code = '2330'}) =>
        ComposeForm(ledger, type: EntryType.sell, day: day(2026, month, 5))
          ..holding = code
          ..setShares(1000)
          ..setPrice(100);

    test('can be chosen for shares bought that day, at half the tax', () {
      final form = sale(book());
      expect(form.dayTradeOffered, isTrue);
      // 100,000 x 0.3% until it is chosen, then x 0.15%.
      expect((form.charges.$2, form.build().dayTrade), (300, false));
      form.dayTrade = true;
      expect((form.charges.$2, form.build().dayTrade), (150, true));
      expect(form.build().tax, 150);
      // A tax typed stays as typed.
      form
        ..tradeTax = 200
        ..dayTrade = false;
      expect(form.charges.$2, 200);
    });

    test('not on a day none were bought, of more than were, or of an ETF', () {
      expect(sale(book(), month: 4).dayTradeOffered, isFalse);
      expect((sale(book())..setShares(1001)).dayTradeOffered, isFalse);
      expect(sale(book(), code: '0050').dayTradeOffered, isFalse);
      expect(
        (sale(book())..changeTrade(EntryType.buy)).dayTradeOffered,
        isFalse,
      );
      // Chosen, then the day is moved: no more one, nor taxed as one.
      final moved = sale(book())
        ..dayTrade = true
        ..date = day(2026, 4, 5);
      expect((moved.charges.$2, moved.build().dayTrade), (300, false));
    });

    test('the shares another sale of that day took are not left for it', () {
      Entry sold(int shares, {bool dayTrade = true}) => Entry(
        id: 's',
        date: day(2026, 3, 5),
        type: EntryType.sell,
        amount: 100 * shares,
        account: 'bank',
        category: investmentCategory,
        holding: '2330',
        shares: shares,
        tax: 15,
        dayTrade: dayTrade,
      );
      expect(sale(book([sold(1)])).dayTradeOffered, isFalse);
      expect((sale(book([sold(1)]))..setShares(999)).dayTradeOffered, isTrue);
      // An ordinary sale takes those held from before.
      expect(sale(book([sold(1, dayTrade: false)])).dayTradeOffered, isTrue);
      // Changed, it can be one of its own shares still.
      final ledger = book([sold(1000)]);
      final form = ComposeForm(
        ledger,
        type: EntryType.sell,
        editing: ledger.entries.byId('s'),
      );
      expect((form.dayTradeOffered, form.build().dayTrade), (true, true));
      form.dayTrade = false;
      expect(form.build().dayTrade, isFalse);
    });
  });

  group('二代健保 of a dividend', () {
    ComposeForm dividend(String code, int amount) =>
        ComposeForm(demoLedger(), type: EntryType.dividend)
          ..holding = code
          ..setAmount(amount);

    test('of shares is worked out from the amount', () {
      // 30,000 x 2.11% = 633; below 20,000 none is taken.
      expect(dividend('2330', 30000).build().tax, 633);
      expect(dividend('2881A', 20000).build().tax, 422);
      expect(dividend('2330', 19999).build().tax, 0);
    });

    test('of an ETF, a receipt or a note is not: only the notice says', () {
      for (final code in [
        '0056',
        '00919',
        '00679B',
        '00982D',
        '00631L',
        '9105',
        '020000',
        '01001T',
      ]) {
        final form = dividend(code, 30000);
        expect(form.premiumKnown, isFalse, reason: code);
        expect(form.build().tax, 0, reason: code);
      }
      expect(dividend('2330', 30000).premiumKnown, isTrue);
    });

    test('typed from the notice, it stays when the amount is changed', () {
      final form = dividend('0056', 30000)
        ..premium = 120
        ..setAmount(31000);
      expect(form.build().tax, 120);
      // That of shares is worked out again, as their amount decides it:
      // 31,000 x 2.11% = 654.1.
      final shares = dividend('2330', 30000)
        ..premium = 120
        ..setAmount(31000);
      expect(shares.build().tax, 654);
    });

    test('kept with an ETF before, it stays as it was kept', () {
      final ledger = demoLedger();
      final kept = Entry(
        id: 'd',
        date: DateTime.utc(2026, 10, 2),
        type: EntryType.dividend,
        amount: 30000,
        account: ledger.accounts.all.first.id,
        category: dividendCategory,
        holding: '0056',
        tax: 633,
      );
      ledger.entryCommands.add(kept);
      final form = ComposeForm(ledger, type: kept.type, editing: kept)
        ..note = '第三季';
      expect(form.build().tax, 633);
    });
  });
}
