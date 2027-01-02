import 'dart:convert';

import 'package:core/foundation_values.dart';
import 'package:core/fx/dated_figures.dart' show DatedFigures, FoundOn;
import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:domain/investments.dart'
    show DoubtedFigure, doubtsStanding, takesFetched;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:market/market_data.dart';

import '../app_holidays.dart';
import 'codec/market_days.dart';
import 'market_rows.dart';

// What a fetch's closes and rates make of those kept: each weighed
// against the one kept, taken or doubted, and the rows to write.
// `MarketSync` fetches, and writes them.

/// How many times the splits, stock dividends and reductions the book
/// holds of a stock after a day multiplied its shares, null for none.
typedef ReshapedBy = double? Function(String code, DateTime? day);

/// The closes of one fetch, weighed against those kept one by one
/// ([take]) and, once all are in, [settled].
final class FetchedCloses {
  FetchedCloses(
    this._kept, {
    required DateTime today,
    required this._marketToday,
    required this._reshapedBy,
  }) : _doubts = doubtsStanding(_kept.doubtedCloses, today) {
    // A doubt too old to weigh a fetch by is let go of.
    _changed = _doubts.length != _kept.doubtedCloses.length;
  }

  final Market _kept;

  /// The market's day: a close is ahead of Taipei's today, not the
  /// phone's, so one fetched abroad west of Taipei is not refused.
  final DateTime _marketToday;
  final ReshapedBy _reshapedBy;

  late final _dated = datedOfMarket(_kept).closes;
  late final _byDay = MarketDayWrites(_kept.history);
  late final _prices = {..._kept.prices};
  late final _moves = {..._kept.moves};
  late final _names = {..._kept.names};
  late final _days = {..._kept.days};
  late DateTime? _quotedOn = _kept.quotedOn;
  final Map<String, DoubtedFigure> _doubts;

  /// The prices typed by hand that still stand, once [settled].
  late final Map<String, TypedClose> typed;

  /// Whether a price typed by hand was let go of for a close fetched.
  bool get typedGone => typed.length != _kept.typed.length;

  /// Whether anything kept is to change, the days' own rows
  /// ([MarketDayWrites.rows]) aside.
  bool get changed => _changed || typedGone;
  var _changed = false;

  /// The codes no close was found for, with none kept from before.
  final missed = <String>[];

  /// The codes whose close was set aside: too far from the one kept.
  final doubted = <String>[];

  /// Whether an exchange could not be reached for some code: said once
  /// for all, not per code.
  bool get offline => _offline;
  var _offline = false;

  /// Each day's closes, to be written beside [quotesRow].
  MarketDayWrites get byDay => _byDay;

  /// Weighs [close], fetched for [code]; null when none was found, or
  /// when its exchange [failed] to answer.
  void take(String code, StockClose? close, {required bool failed}) {
    final price = close == null ? null : parseDecimal(close.decimalPrice);
    if (close == null || price == null) {
      // No trade today with a close kept: the kept one stands, nothing
      // to say. Only a code with neither is not found.
      if (failed) {
        _offline = true;
      } else if (!_prices.containsKey(code)) {
        missed.add(code);
      }
      return;
    }
    final day = close.asOf.asUtcMidnight;
    // A day list still of an earlier day than the close kept, which the
    // quote board gave: the newer one stands. One kept of a day ahead (an
    // earlier version's) is no newer close.
    if (_days[code] case final on?
        when day.isBefore(on) && !on.isAfter(_marketToday)) {
      return;
    }
    // A close dated after today is no close; one too far from the one
    // kept is doubted. Either way the one kept stays, with its day, and
    // the day the holdings are quoted on does not move for it.
    if (day.isAfter(_marketToday)) {
      missed.add(code);
    } else if (_taken(code, price, day)) {
      _keep(code, close, price, day);
    } else {
      _doubt(code, price, day);
    }
  }

  /// Whether [price] of [day] stands against the close kept for its day,
  /// or the nearest day before it, else the latest kept.
  bool _taken(String code, double price, DateTime day) {
    final against = weighedAgainst(
      _dated,
      code,
      BusinessDate.of(day),
      latest: _prices[code],
      latestOn: _days[code],
      fetched: _kept.history.closesFetched[code] ?? const {},
    );
    return takesFetched(
      kept: against.figure,
      fetched: price,
      keptDaysAgo: _daysAgo(against.on, day),
      doubtedBefore: _doubts[code],
      on: day,
      reshapedBy: _reshapedBy(code, against.sharesAfter),
    );
  }

  /// Sets [price] aside, kept to weigh the next fetch by, with its day.
  void _doubt(String code, double price, DateTime day) {
    doubted.add(code);
    final doubt = (figure: price, day: day);
    if (_doubts[code] != doubt && price.isFinite && price > 0) {
      _doubts[code] = doubt;
      _changed = true;
    }
  }

  /// Keeps [price] as the latest close and for its [day]; the close it
  /// replaces is kept for its own day first.
  void _keep(String code, StockClose close, double price, DateTime day) {
    if (_doubts.remove(code) != null) _changed = true;
    _byDay.keep(
      MarketSeries.closes,
      code,
      BusinessDate.of(day),
      price,
      kept: _prices[code],
      keptOn: _dateOf(_days[code]),
      fetchedOn: BusinessDate.of(_marketToday),
    );
    if (_quotedOn?.isBefore(day) ?? true) {
      _quotedOn = day;
      _changed = true;
    }
    _put(_days, code, day);
    _put(_prices, code, price);
    _put(_moves, code, _moveOf(code, close, price));
    if (close.name case final name?) _put(_names, code, name);
  }

  /// How far [price] is from the close of the session before, as the
  /// exchange gives it with [close]; null when it gives none, or one from
  /// another price than the close kept of that session. So it is on the day
  /// a stock goes without its dividend: TWSE's day list then writes a move
  /// of 0, whatever the price did, and a move from the price less the
  /// dividend is not the day's either.
  double? _moveOf(String code, StockClose close, double price) {
    final move = parseDecimal(close.decimalChange ?? '');
    if (move == null) return null;
    final before = _dated.exactly(
      code,
      AppHolidays.market.onOrBefore(close.asOf.addDays(-1)).value,
    );
    // Prices are written to the cent.
    final same = before == null || (price - move - before).abs() < 0.005;
    return same ? move : null;
  }

  /// Puts [value] under [code], or takes what is there away for null.
  void _put<T>(Map<String, T> into, String code, T? value) {
    if (into[code] == value) return;
    _changed = true;
    if (value == null) {
      into.remove(code);
    } else {
      into[code] = value;
    }
  }

  /// Once every close is in: a price typed by hand gives way to a close
  /// fetched since, and a day kept from before that is after today
  /// (written by an earlier version) is let go of, as the holdings are
  /// quoted on no day ahead.
  void settled() {
    typed = typedLeft(_kept.typed, _prices, _days);
    if (!(_quotedOn?.isAfter(_marketToday) ?? false)) return;
    _quotedOn = null;
    for (final day in _days.values) {
      if (day.isAfter(_marketToday)) continue;
      if (_quotedOn?.isBefore(day) ?? true) _quotedOn = day;
    }
    _changed = true;
  }

  /// The row of the latest closes, as written.
  String get quotesRow => jsonEncode({
    'prices': _prices,
    'moves': _moves,
    'names': _names,
    'days': {
      for (final MapEntry(:key, :value) in _days.entries)
        key: value.toIso8601String(),
    },
    'on': ?_quotedOn?.toIso8601String(),
    ..._doubtsJson('doubted', _doubts),
  });
}

/// The rates of one [DayRates] fetched, weighed against those kept,
/// buying and selling alike: the sources give one rate for each currency,
/// the middle one.
///
/// A rate too far from the one kept is doubted unless there is reason to
/// take it (found again on another day, or the one kept old): the one kept
/// stays, and the doubted one is kept to weigh the next fetch by.
final class FetchedRates {
  FetchedRates(this._kept, this._board) {
    final quoted = {
      for (final MapEntry(key: code, value: rate) in _board.rates.entries)
        code: rate.numerator / rate.denominator,
    };
    _buying = _weighed(
      MarketSeries.buying,
      quoted,
      _kept.rates,
      _kept.doubtedRates,
    );
    _selling = _weighed(
      MarketSeries.selling,
      quoted,
      _kept.sellRates,
      _kept.doubtedSellRates,
    );
    _keptDays = carryLeftOut(
      _kept,
      quoted,
      quoted,
      _buying.taken,
      _selling.taken,
    );
  }

  final Market _kept;
  final DayRates _board;
  late final _boardDay = _board.asOf.asUtcMidnight;
  late final _dated = datedOfMarket(_kept);
  late final _byDay = MarketDayWrites(_kept.history);
  late final ({Map<String, double> taken, Map<String, DoubtedFigure> held})
  _buying;
  late final ({Map<String, double> taken, Map<String, DoubtedFigure> held})
  _selling;

  /// The days of the rates this board left out, by code.
  late final Map<String, String> _keptDays;

  /// The currencies whose rate was set aside.
  final doubted = <String>{};

  /// Whether any rate is another than the one kept.
  late final moved =
      !mapEquals(_buying.taken, _kept.rates) ||
      !mapEquals(_selling.taken, _kept.sellRates);

  /// Each day's rates, to be written beside [ratesRow].
  late final Map<String, String> dayRows = _byDay.rows;

  /// Whether there is anything to write: rates at all, and a change in
  /// them, in a day's, or in what is doubted.
  bool get changed =>
      _buying.taken.isNotEmpty &&
      (moved ||
          dayRows.isNotEmpty ||
          !mapEquals(_buying.held, _kept.doubtedRates) ||
          !mapEquals(_selling.held, _kept.doubtedSellRates));

  ({Map<String, double> taken, Map<String, DoubtedFigure> held}) _weighed(
    MarketSeries series,
    Map<String, double> quotes,
    Map<String, double> before,
    Map<String, DoubtedFigure> doubtedBefore,
  ) {
    final onBoard = BusinessDate.of(_boardDay);
    final taken = <String, double>{};
    // As for closes: a doubt of a code not on this board is kept to weigh
    // its next fetch by, until it is too old to.
    final held = doubtsStanding(doubtedBefore, _boardDay);
    for (final MapEntry(key: code, value: rate) in quotes.entries) {
      final was = before[code];
      // Weighed against the rate kept for the board's day, or the nearest
      // day before it, else the latest kept.
      final against = weighedAgainst(
        series.of(_dated),
        code,
        onBoard,
        latest: was,
        latestOn: _kept.ratesOn,
      );
      if (takesFetched(
        kept: against.figure,
        fetched: rate,
        keptDaysAgo: _daysAgo(against.on, _boardDay),
        doubtedBefore: held[code],
        on: _boardDay,
      )) {
        taken[code] = rate;
        held.remove(code);
        // Kept for the board's day; the rate it replaces is kept for its
        // own day first.
        _byDay.keep(
          series,
          code,
          onBoard,
          rate,
          kept: was,
          keptOn: _dateOf(_kept.ratesOn),
        );
      } else {
        doubted.add(code);
        if (rate.isFinite && rate > 0) {
          held[code] = (figure: rate, day: _boardDay);
        }
        if (was != null) taken[code] = was;
      }
    }
    return (taken: taken, held: held);
  }

  /// The row of the latest rates, as written. The board's day moves only
  /// with a rate taken: it is the day the rates kept are of.
  String get ratesRow {
    final keptOn = _dateOf(_kept.ratesOn);
    return jsonEncode({
      'asOf': moved || keptOn == null ? '${_board.asOf}' : '$keptOn',
      'rates': _buying.taken,
      'sell': _selling.taken,
      if (_keptDays.isNotEmpty) 'days': _keptDays,
      ..._doubtsJson('doubted', _buying.held),
      ..._doubtsJson('doubtedSell', _selling.held),
    });
  }
}

/// What a figure fetched for [day] is weighed against: the one [dated]
/// keeps for that day or the nearest day before it, with its day, else
/// the [latest] kept, of [latestOn]; and the day after whose splits it is
/// a price of the shares before (`sharesAfter`): its own day, or, fetched
/// on a later day as [fetched] names it, the day before that.
({double? figure, DateTime? on, DateTime? sharesAfter}) weighedAgainst(
  DatedFigures dated,
  String key,
  BusinessDate day, {
  required double? latest,
  required DateTime? latestOn,
  Map<BusinessDate, BusinessDate> fetched = const {},
}) => switch (dated.on(key, day)) {
  (:final figure, of: final of?, found: FoundOn.theDay || FoundOn.earlierDay) =>
    (
      figure: figure,
      on: of.asUtcMidnight,
      sharesAfter: (fetched[of]?.addDays(-1) ?? of).asUtcMidnight,
    ),
  _ => (figure: latest, on: latestOn, sharesAfter: latestOn),
};

/// How many days before [day] the figure of [on] is; null without one.
int? _daysAgo(DateTime? on, DateTime day) =>
    on == null ? null : day.difference(on).inDays;

BusinessDate? _dateOf(DateTime? day) =>
    day == null ? null : BusinessDate.of(day);

/// [doubts] as kept in a market row: the figures under [field], their
/// days under [field]`On` (marketFrom); nothing when there are none.
Map<String, Object> _doubtsJson(
  String field,
  Map<String, DoubtedFigure> doubts,
) => {
  if (doubts.isNotEmpty) ...{
    field: {
      for (final MapEntry(:key, :value) in doubts.entries) key: value.figure,
    },
    '${field}On': {
      for (final MapEntry(:key, :value) in doubts.entries)
        key: value.day.toIso8601String(),
    },
  },
};
