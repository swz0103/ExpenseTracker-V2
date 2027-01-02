// The market rows of a book: the latest closes and board, and the day
// rows of the dated table, read, checked and folded.
import 'dart:convert';

import 'package:core/time/calendar_day.dart';
import 'package:domain/investments.dart' show DoubtedFigure;
import 'package:core/fx/dated_figures.dart' show MarketHistory;
import 'package:ledger_trade_costs/rules/instruments.dart'
    show quotedInForeignCurrency;
import 'package:storage/storage.dart';

import '../models/models.dart';
import 'codec/market_days.dart';

import 'package:core/time/utc_days.dart';

/// The shelf of the closes and board last fetched.
const marketShelf = 'market';

/// The closes and board last fetched, from the [marketShelf] rows.
typedef Market = ({
  Map<String, double> prices,
  Map<String, double> moves,
  Map<String, String> names,
  Map<String, DateTime> days,
  DateTime? quotedOn,
  Map<String, double> rates,
  Map<String, double> sellRates,
  Map<String, DoubtedFigure> doubtedCloses,
  Map<String, DoubtedFigure> doubtedRates,
  Map<String, DoubtedFigure> doubtedSellRates,
  DateTime? ratesOn,

  /// The rates of [rates] and [sellRates] an earlier board gave, kept
  /// while a later one left their currency out: each with the
  /// day of the board it is of, not [ratesOn].
  Map<String, DateTime> rateDays,
  MarketHistory history,

  /// The prices typed by hand for stocks no source had a close of, by
  /// code, each with the day it was typed for: the last of the three
  /// layers (the day lists, TWSE's quote board, a price typed). Kept
  /// apart from [prices], which only a fetch writes: a close fetched for
  /// that day or later takes its place ([typedStands]).
  Map<String, TypedClose> typed,
});

/// A price typed by hand (`Market.typed`) and the day it is for.
typedef TypedClose = ({double price, DateTime on});

/// The shelf of the prices typed by hand (`Market.typed`): apart
/// from [marketShelf], so a version before them, which knows the market
/// rows it reads and refuses any other there, restores a backup holding
/// them and keeps them aside (`knownShelves`) rather than refuse it.
const typedShelf = 'typed';

/// The rows a [Market] is read from in [store]: the market's, and the
/// prices typed by hand beside them.
List<StoredRow> marketRowsOf(EncryptedDatabase store) => [
  ...store.rows(shelf: marketShelf),
  ...store.rows(shelf: typedShelf),
];

/// The one row of [typedShelf], read with the market rows
/// (`readMarket` takes it beside them).
const typedRow = 'typed';

/// The prices of [typed] that still stand once [prices] were fetched,
/// each dated in [days]: one gives way to a close fetched for its day or
/// later, as the third layer stands only until a source has one.
Map<String, TypedClose> typedLeft(
  Map<String, TypedClose> typed,
  Map<String, double> prices,
  Map<String, DateTime> days,
) => {
  for (final MapEntry(key: code, value: t) in typed.entries)
    if (!prices.containsKey(code) ||
        days[code] == null ||
        t.on.isAfter(days[code]!))
      code: t,
};

/// The [typedRow] holding [typed]: each code's price, and the market day
/// it was typed on, as the reader takes them back.
String typedJson(Map<String, TypedClose> typed) => jsonEncode({
  'prices': {
    for (final MapEntry(:key, :value) in typed.entries) key: value.price,
  },
  'on': {
    for (final MapEntry(:key, :value) in typed.entries)
      key: '${BusinessDate.of(value.on)}',
  },
});

/// The closes and board last fetched, from [rows] of [marketShelf].
/// Throws for a row that cannot be read.
Market marketFrom(List<StoredRow> rows) => _marketFrom([
  for (final row in rows) (row.id, () => jsonDecode(row.body)),
], {});

/// Throws for the [marketShelf] row [id] that cannot be read, as
/// [marketFrom] does, from its body already decoded, [json]: a restore's
/// check decodes each record once.
void checkMarketRow(String id, Object? json) =>
    _marketFrom([(id, () => json)], {});

/// The closes and board last fetched, from [rows] of [marketShelf]: each
/// day row read once, each of the few latest rows (the closes, the
/// board) read alone to be checked, then with the others; one that
/// cannot be read is left out, [report] told what reading it threw (a
/// close or rate kept that cannot be read is fetched again). Without [history], the day rows are not read at all,
/// for a reader that needs only the latest figures (they are
/// most of the rows).
Market readMarket(
  List<StoredRow>? rows, {
  void Function(Object error, StackTrace stack) report = _unreported,
  bool history = true,
}) {
  final latest = <StoredRow>[];
  final days = <BusinessDate, DayFigures>{};
  for (final row in rows ?? const <StoredRow>[]) {
    if (row.id.startsWith(marketDayPrefix)) {
      if (!history) continue;
      try {
        days[marketDayOf(row.id)!] = dayFiguresOf(row.body);
      } on Object catch (error, stack) {
        // Told to [report]: a day that cannot be read is fetched again.
        report(error, stack);
      }
      continue;
    }
    try {
      marketFrom([row]);
      latest.add(row);
    } on Object catch (error, stack) {
      // Told to [report]: a row that cannot be read is left out.
      report(error, stack);
    }
  }
  return _marketFrom([
    for (final row in latest) (row.id, () => jsonDecode(row.body)),
  ], days);
}

Market _marketFrom(
  List<(String, Object? Function())> rows,
  Map<BusinessDate, DayFigures> dayRows,
) {
  final prices = <String, double>{};
  final moves = <String, double>{};
  final names = <String, String>{};
  final days = <String, DateTime>{};
  final rates = <String, double>{};
  final sellRates = <String, double>{};
  final doubtedCloses = <String, DoubtedFigure>{};
  final doubtedRates = <String, DoubtedFigure>{};
  final doubtedSellRates = <String, DoubtedFigure>{};
  DateTime? quotedOn;
  DateTime? ratesOn;
  final rateDays = <String, DateTime>{};
  final typed = <String, TypedClose>{};
  Map<String, Object?> part(Map<String, Object?> json, String key) =>
      json[key] as Map<String, Object?>? ?? const {};
  // A close kept of an ETF quoted in a foreign currency, by a version that
  // took it for NT$, is left out; its name and a price typed stay.
  Iterable<MapEntry<String, Object?>> closesIn(
    Map<String, Object?> json,
    String key,
  ) => part(json, key).entries.where((e) => !quotedInForeignCurrency(e.key));
  // What the last fetch doubted, kept beside the figures, each
  // with its day under [field]`On`; a row kept before has none. A doubt
  // kept with no day (by an older app) is read as too old to weigh.
  void doubted(
    Map<String, Object?> json,
    String field,
    Map<String, DoubtedFigure> to,
  ) {
    final days = part(json, '${field}On');
    for (final MapEntry(:key, :value) in closesIn(json, field)) {
      if (value is! num) throw FormatException(field);
      if (days[key] case final String on) {
        if (DateTime.tryParse(on) case final d?) {
          to[key] = (figure: value.toDouble(), day: dayOf(d));
        }
      }
    }
  }

  for (final (id, decoded) in rows) {
    // A day's rates and closes, read below.
    if (marketDayOf(id) case final day?) {
      dayRows[day] = dayFiguresFrom(decoded());
      continue;
    }
    final json = decoded() as Map<String, Object?>;
    switch (id) {
      case 'quotes':
        for (final MapEntry(:key, :value) in closesIn(json, 'prices')) {
          prices[key] = (value! as num).toDouble();
        }
        for (final MapEntry(:key, :value) in closesIn(json, 'moves')) {
          moves[key] = (value! as num).toDouble();
        }
        for (final MapEntry(:key, :value) in part(json, 'names').entries) {
          names[key] = value! as String;
        }
        for (final MapEntry(:key, :value) in closesIn(json, 'days')) {
          days[key] = DateTime.parse(value! as String);
        }
        if (json['on'] case final String on) quotedOn = DateTime.parse(on);
        doubted(json, 'doubted', doubtedCloses);
      case 'rates':
        for (final MapEntry(:key, :value) in part(json, 'rates').entries) {
          rates[key] = (value! as num).toDouble();
        }
        // The selling rates, of a board kept by a version that valued debts at
        // them; others have none.
        for (final MapEntry(:key, :value) in part(json, 'sell').entries) {
          if (value is! num) throw const FormatException('sell');
          sellRates[key] = value.toDouble();
        }
        doubted(json, 'doubted', doubtedRates);
        doubted(json, 'doubtedSell', doubtedSellRates);
        // A rate kept from an earlier board, with its day.
        for (final MapEntry(:key, :value) in part(json, 'days').entries) {
          if (value is! String) throw const FormatException('days');
          rateDays[key] = dayOf(DateTime.parse(value));
        }
        // The board's day: what a rate doubted is weighed by; a
        // day that cannot be read only leaves it unknown.
        if (json['asOf'] case final String on) {
          if (DateTime.tryParse(on) case final d?) {
            ratesOn = dayOf(d);
          }
        }
      case typedRow:
        final on = part(json, 'on');
        for (final MapEntry(:key, :value) in part(json, 'prices').entries) {
          final day = on[key];
          if (value is! num ||
              !value.isFinite ||
              value <= 0 ||
              day is! String) {
            throw const FormatException('typed');
          }
          typed[key] = (
            price: value.toDouble(),
            on: dayOf(DateTime.parse(day)),
          );
        }
    }
  }
  return (
    prices: prices,
    moves: moves,
    names: names,
    days: days,
    quotedOn: quotedOn,
    rates: rates,
    sellRates: sellRates,
    doubtedCloses: doubtedCloses,
    doubtedRates: doubtedRates,
    doubtedSellRates: doubtedSellRates,
    ratesOn: ratesOn,
    rateDays: rateDays,
    history: historyOf(dayRows),
    typed: typed,
  );
}

void _unreported(Object error, StackTrace stack) {}

/// The market [rows] with the months ended more than
/// [marketDaysKeptWhole] days before [today] folded into one day row
/// each (`foldedDays`); the changes to keep that so; and the
/// day rows they were worked out from (`from`, body by id), whose month
/// a change names, to check the changes against the rows kept when they
/// are written ([foldStillApplies]). Only a month not yet one row on its
/// first day is read, so once folded an opening reads none; a
/// day row that cannot be read is left as it is, [report] told why.
({List<StoredRow> rows, List<RowChange> changes, Map<String, String> from})
foldedMarket(
  List<StoredRow>? rows,
  BusinessDate today, {
  void Function(Object error, StackTrace stack) report = _unreported,
}) {
  final all = rows ?? const <StoredRow>[];
  final months = _foldedMonths(all, today, report);
  if (months.isEmpty) return (rows: all, changes: const [], from: const {});
  final old = <BusinessDate, DayFigures>{};
  final from = <String, String>{};
  for (final MapEntry(value: kept) in months.entries) {
    for (final (day, row) in kept) {
      try {
        old[day] = dayFiguresOf(row.body);
        from[row.id] = row.body;
      } on Object catch (error, stack) {
        // Told to [report]: a row that cannot be read is left out.
        report(error, stack);
      }
    }
  }
  final folded = foldedDays(old, today);
  if (folded.isEmpty) return (rows: all, changes: const [], from: const {});
  return (
    rows: [
      for (final row in all)
        if (!folded.containsKey(row.id)) row,
      for (final MapEntry(key: id, value: body) in folded.entries)
        if (body != null) StoredRow(0, marketShelf, id, body),
    ],
    changes: [
      for (final MapEntry(key: id, value: body) in folded.entries)
        body == null
            ? RowChange.drop(marketShelf, id)
            : RowChange.put(marketShelf, id, body),
    ],
    from: from,
  );
}

/// Whether the changes [foldedMarket] worked out from the day rows
/// [from] still fold the market [rows] kept now: every day row of the
/// months they name is as it was, none added or taken away since. A
/// change of those months in between (a month report's closes, a
/// restore) leaves the fold to the next opening.
bool foldStillApplies(Map<String, String> from, List<StoredRow> rows) {
  final months = {for (final id in from.keys) _monthOf(id)};
  var seen = 0;
  for (final row in rows) {
    if (!row.id.startsWith(marketDayPrefix)) continue;
    if (!months.contains(_monthOf(row.id))) continue;
    if (from[row.id] != row.body) return false;
    seen++;
  }
  return seen == from.length;
}

/// The month of the day row [id] (`day:2026-01-15` → `day:2026-01`);
/// an id too short to name one, as it is.
String _monthOf(String id) {
  const length = marketDayPrefix.length + 7;
  return id.length < length ? id : id.substring(0, length);
}

/// The day rows of [rows] by the first day of their month, for each
/// month ended more than [marketDaysKeptWhole] days before [today] that
/// is not one row on its first day already; told only by the rows' ids,
/// none of their bodies read.
Map<BusinessDate, List<(BusinessDate, StoredRow)>> _foldedMonths(
  List<StoredRow> rows,
  BusinessDate today,
  void Function(Object error, StackTrace stack) report,
) {
  final folded = foldedMonthBy(today);
  final months = <BusinessDate, List<(BusinessDate, StoredRow)>>{};
  for (final row in rows) {
    if (!row.id.startsWith(marketDayPrefix)) continue;
    final BusinessDate day;
    try {
      day = marketDayOf(row.id)!;
    } on Object catch (error, stack) {
      // Told to [report]: a row that cannot be read is left out.
      report(error, stack);
      continue;
    }
    final first = folded(day);
    if (first != null) (months[first] ??= []).add((day, row));
  }
  months.removeWhere(
    (first, kept) => kept.length == 1 && kept.single.$1 == first,
  );
  return months;
}

/// A reference price and name for each stock with a kept close: the
/// holdings a book starts from.
/// A price typed by hand stands in for the close kept when it is for a
/// later day, or none is kept ([typedStands]).
List<Holding> holdingsOf(Market market) => [
  for (final code in {...market.prices.keys, ...market.typed.keys})
    Holding(
      code,
      market.names[code] ?? code,
      shares: 0,
      price: typedStands(market, code)
          ? market.typed[code]!.price
          : market.prices[code]!,
      cost: 0,
      change: 0,
    ),
];

/// Whether [code]'s price typed by hand stands in for its close: there is
/// one, and no close was fetched for its day or later.
bool typedStands(Market market, String code) {
  final typed = market.typed[code];
  if (typed == null) return false;
  final fetched = market.days[code];
  if (!market.prices.containsKey(code) || fetched == null) return true;
  return typed.on.isAfter(fetched);
}

/// The day of each stock's price as the holdings show it: its close's,
/// or the day a price typed by hand that stands in for it is for.
Map<String, DateTime> quoteDaysOf(Market market) => {
  ...market.days,
  for (final code in market.typed.keys)
    if (typedStands(market, code)) code: market.typed[code]!.on,
};

/// Each stock's change on its last trading day, but of none whose price
/// typed by hand stands: that day's change is not of the price shown.
Map<String, double> movesOf(Market market) => {
  for (final MapEntry(:key, :value) in market.moves.entries)
    if (!typedStands(market, key)) key: value,
};

/// The codes whose price as the holdings show it was typed by hand.
Set<String> typedCodesOf(Market market) => {
  for (final code in market.typed.keys)
    if (typedStands(market, code)) code,
};

/// The rates of [kept] whose currency the board just fetched left out
/// ([quoted] and [quotedSelling] being those on it), put into [rates] and [sell] as they were
/// kept: its accounts are still valued. Each with the day of the
/// board it is of, for the stored row's `days`.
Map<String, String> carryLeftOut(
  Market kept,
  Map<String, double> quoted,
  Map<String, double> quotedSelling,
  Map<String, double> rates,
  Map<String, double> sell,
) {
  final days = <String, String>{};
  for (final code in {...kept.rates.keys, ...kept.sellRates.keys}) {
    if (quoted.containsKey(code) || quotedSelling.containsKey(code)) continue;
    final on = kept.rateDays[code] ?? kept.ratesOn;
    if (on == null) continue;
    if (kept.rates[code] case final rate?) rates[code] = rate;
    if (kept.sellRates[code] case final rate?) sell[code] = rate;
    days[code] = '${BusinessDate.of(on)}';
  }
  return days;
}

/// The dated rates and closes of [market] (`datedMarket`).
MarketHistory datedOfMarket(Market market) => datedMarket(
  history: market.history,
  rates: market.rates,
  sellRates: market.sellRates,
  ratesOn: market.ratesOn,
  rateDays: market.rateDays,
  prices: market.prices,
  days: market.days,
);
