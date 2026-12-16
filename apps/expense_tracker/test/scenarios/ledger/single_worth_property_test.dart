import 'dart:math';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:core/money/price.dart' show timesPrice;
import 'package:expense_tracker/src/core/ledger/journal/valuation.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/market_days.dart'
    show datedMarket;
import 'package:expense_tracker/src/core/ledger/services/dated_worth.dart';
import 'package:expense_tracker/src/features/debts/model/debts.dart'
    show owedFromAll;
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart' show Day, quantityScale;

import '../../support/fuzz.dart';
import '../../support/old_worth.dart';

/// ARC-06 (`balance-net-worth`): the one net worth (`netWorth(day)`) and
/// the one valuation of shares on a day (`sharesWorth`), every caller
/// asking them, give what the copies they replaced gave, over random
/// books: several currencies, rates missing or kept from days before,
/// accounts left out of the net worth and archived, people lent to,
/// cards and loans, shares split and reduced at closes of scattered days.
void main() {
  for (var seed = 0; seed < fuzzSeeds * 4; seed++) {
    test('seed $seed: the one net worth is what the copies gave', () {
      final random = Random(20261216 + seed);
      final today = DateTime.utc(2026, 10, 1 + random.nextInt(60));
      final ledger = _randomLedger(random, today);
      final balances = ledger.balanceService;
      final days = [
        today,
        today.add(const Duration(days: 30)),
        DateTime.utc(2025, 12, 31),
        for (var i = 0; i < 12; i++)
          today.subtract(Duration(days: random.nextInt(220))),
      ];
      for (final day in days) {
        final now = balances.netWorth(day);
        final was = oldNetWorth(ledger, day);
        final at = '$day';
        expect(now.saved, was.saved, reason: 'saved $at');
        expect(now.invested, was.invested, reason: 'invested $at');
        expect(now.lent, was.lent, reason: 'lent $at');
        expect(now.owed, was.owed, reason: 'owed $at');
        expect(now.heldBy, was.heldBy, reason: 'heldBy $at');
        expect(now.owedBy, was.owedBy, reason: 'owedBy $at');
        expect(balances.netWorthAt(day), was.net, reason: 'net $at');
      }
      // What was `assets`, `cardDebt` and `loanDebt`: the parts of
      // today's net worth, as they were worked out from it.
      final todays = balances.netWorth(today);
      expect(todays.held, oldAssets(ledger));
      expect(_owedOn(ledger, todays, AccountKind.card), oldCardDebt(ledger));
      expect(_owedOn(ledger, todays, AccountKind.loan), oldLoanDebt(ledger));
      // An account's worth today, as the debts page, the accounts' order,
      // its card and the modules ask it, is what the net worth counts it
      // at; and what the copy at the rates map alone gave, for every
      // currency the board still quotes. One whose rate only the dated
      // table keeps (GBP here) was 0 there: the wrong-number fix below.
      final market = ledger.marketData;
      for (final a in ledger.accounts.all) {
        final worth = balances.worthOf(a);
        if (a.inNetWorth) {
          final counted = todays.heldBy[a.id] ?? -(todays.owedBy[a.id] ?? 0);
          expect(worth, counted, reason: 'counted ${a.id}');
        }
        final keptOnly =
            market.rates[a.currency] == null &&
            market.history.buying.latestOf(a.currency) != null;
        if (!keptOnly) {
          expect(worth, oldWorthToday(ledger, a), reason: 'worthOf ${a.id}');
          expect(
            balances.ratedWorthOf(a),
            a.currency == 'TWD'
                ? balances.balance(a.id)
                : oldValueAtHome(market, balances.balance(a.id), a.currency),
            reason: 'ratedWorthOf ${a.id}',
          );
          expect(
            balances.unrated.contains(a),
            a.foreign &&
                a.inNetWorth &&
                market.rateOf(a.currency) == null &&
                !(a.archived && balances.balance(a.id) == 0),
            reason: 'unrated ${a.id}',
          );
        }
      }
      // The holdings' worth today, as the investments page shows it, is
      // the net worth's.
      expect(ledger.holdings.marketValue, todays.invested);
      // The journal values a unit as the app does.
      final valuer = appValuer(
        holdings: ledger.holdings,
        market: ledger.marketData,
      );
      for (final day in days) {
        final asOf = Day.of(BusinessDate.of(day));
        for (final unit in ['2330', '0050', 'USD', 'JPY', 'EUR', 'GBP']) {
          final whole = random.nextInt(4000) - 1000;
          final amount = BigInt.from(whole) * quantityScale;
          final money = BigInt.from(whole * 100);
          final isStock = ledger.holdings.everByCode(unit) != null;
          expect(
            valuer(unit, isStock ? amount : money, asOf),
            oldValuer(ledger, unit, isStock ? amount : money, day),
            reason: '$unit $whole $day',
          );
        }
      }
    });
  }

  test('ARC-06 wrong-number fix: a currency whose rate only the dated '
      'table keeps counts at it everywhere, as in the net worth', () {
    // The board no longer quotes GBP and today's rates have none; the
    // dated table keeps a board of 40 days ago (a book whose rates row
    // lost it). The net worth counts it at that rate (D58: else the
    // latest kept), and the accounts page says the rate stopped
    // (`staleRates`). Before, the account's own worth (the debts page,
    // the account's card, the accounts' order, the modules) counted it
    // at nothing and listed it 尚未取得臺銀匯率…暫不計入總額, while the
    // total above that line had it in.
    final today = DateTime.utc(2026, 10, 31);
    final ledger = Ledger(
      today: today,
      accounts: const [
        Account('gbp', '英鎊', AccountKind.bank, 10000, currency: 'GBP'),
        Account('tom', '湯姆', AccountKind.receivable, 5000, currency: 'GBP'),
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      rates: const {'USD': 32.0},
      history: MarketHistory(
        buying: DatedFigures({
          'GBP': {BusinessDate(2026, 9, 21): 40.0},
          'USD': {BusinessDate(2026, 10, 31): 32.0},
        }),
      ),
    );
    final balances = ledger.balanceService;
    final gbp = ledger.account('gbp');
    final tom = ledger.account('tom');
    // £100.00 x 40 = 4,000; £50.00 x 40 = 2,000.
    expect(balances.netWorth(today).saved, 4000);
    expect(balances.netWorth(today).lent, 2000);
    expect(balances.worthOf(gbp), 4000);
    expect(balances.ratedWorthOf(gbp), 4000);
    expect(balances.worthOf(tom), 2000);
    expect(balances.unrated, isEmpty);
    expect(owedFromAll(balances, [tom]), 2000);
    // What the copies gave.
    expect(oldWorthToday(ledger, gbp), 0);
    expect(oldValueAtHome(ledger.marketData, 10000, 'GBP'), isNull);
  });

  test('a past day counts the shares then held, scaled by each split and '
      'reduction since, at today\'s price when no close is kept', () {
    final today = DateTime.utc(2026, 10, 31);
    Entry trade(String id, int m, int d, EntryType type, int shares) => Entry(
      id: id,
      date: DateTime.utc(2026, m, d),
      type: type,
      amount: type == EntryType.dividend ? 0 : 100000,
      account: 'bank',
      holding: '2330',
      shares: shares,
      split: type == EntryType.dividend && shares > 0,
    );
    final ledger = Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 1000000)],
      categories: const [],
      entries: [
        trade('buy', 8, 1, EntryType.buy, 1000),
        // 1,000 become 3,000; then 3,000 become 1,500.
        trade('split', 9, 1, EntryType.dividend, 2000),
        trade('cut', 10, 1, EntryType.dividend, -1500),
      ],
      holdings: const [
        Holding('2330', '台積電', shares: 0, price: 100, cost: 0, change: 0),
      ],
      budgets: const [],
      recurring: const [],
    );
    final price = ledger.holding('2330')!.price;
    // 8/15: 1,000 then, 1,500 of today's shares.
    expect(
      ledger.balanceService.netWorth(DateTime.utc(2026, 8, 15)).invested,
      timesPrice(1500, price),
    );
    // 9/15: 3,000 then, 1,500 of today's.
    expect(
      ledger.balanceService.netWorth(DateTime.utc(2026, 9, 15)).invested,
      timesPrice(1500, price),
    );
    expect(
      sharesWorth(
        holdings: ledger.holdings,
        market: ledger.marketData,
        held: ledger.holdings.everByCode('2330')!,
        day: DateTime.utc(2026, 8, 15),
        counted: 1000,
      ),
      timesPrice(1500, price),
    );
  });
}

int _owedOn(Ledger ledger, NetWorth worth, AccountKind kind) {
  var total = 0;
  for (final MapEntry(key: id, value: owed) in worth.owedBy.entries) {
    if (ledger.accounts.byId(id)?.kind == kind) total += owed;
  }
  return total;
}

const _currencies = ['TWD', 'USD', 'JPY', 'EUR', 'GBP'];

/// A book of [random] accounts, entries, trades and market figures, the
/// market as a book is read back with it (`datedMarket`: today's board
/// written into the dated table on its day).
Ledger _randomLedger(Random random, DateTime today) {
  DateTime dayAround(int back, int ahead) =>
      today.add(Duration(days: random.nextInt(back + ahead) - back));
  BusinessDate bd(DateTime d) => BusinessDate.of(d);
  int amount(int most) => 1 + random.nextInt(most);
  final accounts = <Account>[
    const Account('bank', '銀行', AccountKind.bank, 500000),
    Account('cash', '現金', AccountKind.cash, random.nextInt(5000)),
    for (var i = 0; i < 6; i++)
      Account(
        'a$i',
        '帳戶$i',
        AccountKind.values[random.nextInt(AccountKind.values.length)],
        random.nextInt(200000) - 100000,
        currency: _currencies[random.nextInt(_currencies.length)],
        inNetWorth: random.nextInt(5) != 0,
        archived: random.nextInt(6) == 0,
        closingDay: 5,
        dueDay: 20,
      ),
    const Account(
      'card',
      '信用卡',
      AccountKind.card,
      -3000,
      closingDay: 1,
      dueDay: 15,
    ),
    const Account('loan', '房貸', AccountKind.loan, -900000),
    const Account('amy', '小美', AccountKind.receivable, 0),
    const Account('ucard', '美元卡', AccountKind.card, -5000, currency: 'USD'),
    const Account('ubank', '美元', AccountKind.bank, 100000, currency: 'USD'),
  ];
  final ids = [for (final a in accounts) a.id];
  final currencyOf = {for (final a in accounts) a.id: a.currency};
  final entries = <Entry>[];
  for (var i = 0; i < 80; i++) {
    final from = ids[random.nextInt(ids.length)];
    final date = dayAround(200, 40);
    switch (random.nextInt(4)) {
      case 0:
        entries.add(
          Entry(
            id: 'i$i',
            date: date,
            type: EntryType.income,
            amount: amount(50000),
            account: from,
          ),
        );
      case 1:
        entries.add(
          Entry(
            id: 'e$i',
            date: date,
            type: EntryType.expense,
            amount: amount(30000),
            account: from,
            installments: random.nextInt(6) == 0 ? 3 : 0,
          ),
        );
      default:
        final to = ids[random.nextInt(ids.length)];
        if (to == from) continue;
        final same = currencyOf[to] == currencyOf[from];
        entries.add(
          Entry(
            id: 't$i',
            date: date,
            type: EntryType.transfer,
            amount: amount(40000),
            account: from,
            to: to,
            fee: random.nextInt(3) == 0 ? amount(100) : 0,
            received: same ? null : amount(40000),
          ),
        );
    }
  }
  // Trades by today, in date order: buys, sales, splits, reductions.
  for (final code in ['2330', '0050']) {
    var held = code == '2330' ? 1000 : 0;
    var date = today.subtract(Duration(days: 200 + random.nextInt(20)));
    for (var i = 0; i < 8; i++) {
      date = date.add(Duration(days: 1 + random.nextInt(25)));
      if (date.isAfter(today)) break;
      final kind = random.nextInt(5);
      if (kind <= 1 || held == 0) {
        final shares = 1 + random.nextInt(2000);
        held += shares;
        entries.add(
          Entry(
            id: '$code-b$i',
            date: date,
            type: EntryType.buy,
            amount: shares * (50 + random.nextInt(50)),
            account: 'bank',
            holding: code,
            shares: shares,
          ),
        );
      } else if (kind == 2) {
        final shares = 1 + random.nextInt(held);
        held -= shares;
        entries.add(
          Entry(
            id: '$code-s$i',
            date: date,
            type: EntryType.sell,
            amount: shares * (50 + random.nextInt(50)),
            account: 'bank',
            holding: code,
            shares: shares,
          ),
        );
      } else if (kind == 3) {
        final more = held * (1 + random.nextInt(3));
        held += more;
        entries.add(
          Entry(
            id: '$code-x$i',
            date: date,
            type: EntryType.dividend,
            amount: 0,
            account: 'bank',
            holding: code,
            shares: more,
            split: true,
          ),
        );
      } else {
        final cut = random.nextInt(4) == 0 ? held : held ~/ 3;
        if (cut == 0) continue;
        held -= cut;
        entries.add(
          Entry(
            id: '$code-r$i',
            date: date,
            type: EntryType.dividend,
            amount: amount(5000),
            account: 'bank',
            holding: code,
            shares: -cut,
          ),
        );
      }
    }
  }
  // The board: some currencies with no rate at all, some with only a
  // buying one; earlier boards on scattered days, some beyond the days a
  // board is taken for (stale).
  final rated = [
    for (final c in _currencies.skip(1))
      if (random.nextInt(4) != 0) c,
  ];
  final ratesOn = today.subtract(Duration(days: random.nextInt(3)));
  final rates = {for (final c in rated) c: 0.2 + random.nextInt(40000) / 1000};
  final sellRates = {
    for (final c in rated)
      if (random.nextBool()) c: rates[c]! + random.nextInt(500) / 1000,
  };
  Map<BusinessDate, double> earlier(double around) => {
    for (var i = 0; i < random.nextInt(6); i++)
      bd(today.subtract(Duration(days: 3 + random.nextInt(200)))):
          around * (0.9 + random.nextInt(200) / 1000),
  };
  final closesOn = <String, Map<BusinessDate, double>>{
    for (final code in ['2330', '0050'])
      if (random.nextInt(4) != 0) code: earlier(80.0 + random.nextInt(40)),
  };
  final prices = {'2330': 100.0 + random.nextInt(50), '0050': 60.0};
  final quoteDays = {
    for (final code in prices.keys)
      code: today.subtract(Duration(days: random.nextInt(2))),
  };
  final history = datedMarket(
    history: MarketHistory(
      buying: DatedFigures({
        for (final c in rated) c: earlier(rates[c]!),
        // A currency no longer on the board, its rates kept from before.
        if (random.nextBool()) 'GBP': earlier(40),
      }),
      selling: DatedFigures({
        for (final c in sellRates.keys) c: earlier(sellRates[c]!),
      }),
      closes: DatedFigures(closesOn),
    ),
    rates: rates,
    sellRates: sellRates,
    ratesOn: ratesOn,
    prices: prices,
    days: quoteDays,
  );
  return Ledger(
    today: today,
    accounts: accounts,
    categories: const [],
    entries: entries,
    holdings: [
      for (final MapEntry(:key, :value) in prices.entries)
        Holding(
          key,
          key,
          shares: key == '2330' ? 1000 : 0,
          price: value,
          cost: key == '2330' ? 80000 : 0,
          change: 0,
        ),
    ],
    budgets: const [],
    recurring: const [],
    rates: rates,
    sellRates: sellRates,
    quoteDays: quoteDays,
    quotedOn: today,
    history: history,
  );
}
