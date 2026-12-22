import 'dart:math';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/market_days.dart'
    show datedMarket;

const _currencies = ['TWD', 'USD', 'JPY', 'EUR', 'GBP'];

/// A book of [random] accounts, entries, trades and market figures, the
/// market as a book is read back with it (`datedMarket`: today's board
/// written into the dated table on its day).
Ledger randomLedger(Random random, DateTime today) {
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
