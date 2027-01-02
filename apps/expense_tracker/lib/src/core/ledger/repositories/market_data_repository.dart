import 'package:core/foundation_values.dart' show BoardSide;
import 'package:core/fx/conversion.dart' as fx;
import 'package:core/time/calendar_day.dart';
import 'package:core/fx/dated_figures.dart'
    show DatedFigures, FigureOn, MarketHistory;
import 'package:domain/investments.dart' show doubtfulMoveKeptDays;

/// What keeps a close the person typed for a stock the market lists
/// none for (the third layer after the day lists and the board): the
/// market feed, which the screens reach through the book without
/// knowing the store it writes to.
abstract interface class TypesCloses {
  /// Keeps [price] as [code]'s close for today until a fetched close
  /// for that day or later replaces it.
  Future<void> typeClose(String code, double price);
}

/// What knows every stock the exchanges list: the market feed.
abstract interface class ListsStocks {
  /// What each listed stock is called, by code; those of a list that
  /// cannot be had left out.
  Future<Map<String, String>> listedNames();
}

/// What the screens and queries may ask of the market data.
abstract interface class MarketDataReader {
  /// The trading day of the newest close the holdings are valued at;
  /// null when none was fetched yet.
  DateTime? get quotedOn;

  /// NT$ for one unit of each foreign currency: the day's rate. Empty
  /// until fetched; the map cannot be changed.
  Map<String, double> get rates;

  /// NT$ for one unit of each foreign currency, what is owed in it is
  /// valued at: the day's rate, or the selling one of a board kept
  /// from 臺灣銀行 (before 2026-12). Empty until fetched,
  /// and for a board kept before the selling rates were; the map cannot
  /// be changed.
  Map<String, double> get sellRates;

  /// Each stock's change per share on its last trading day, by code; the
  /// map cannot be changed.
  Map<String, double> get moves;

  /// The trading day of each stock's kept close, by code; the map cannot
  /// be changed.
  Map<String, DateTime> get quoteDays;

  /// NT$ for one unit of [currency]; null without a rate.
  double? rateOf(String currency);

  /// [code]'s change per share on its last trading day; null without one.
  double? moveOf(String code);

  /// The day of [code]'s kept close when it is older than [quotedOn]: the
  /// last trading day of a stock not traded since, or a close kept from
  /// before when the latest could not be fetched. Null when it is the
  /// latest, or not known.
  DateTime? olderQuote(String code);

  /// The rates and closes kept by day.
  MarketHistory get history;

  /// The codes whose price was typed by hand, no source having a close of
  /// it for that day or later: shown as typed, with [quoteDays]' day.
  Set<String> get typedQuotes;

  /// [currency]'s rate on the [side] of the board for [day], by the one
  /// rule (`DatedFigures.on`): that day's board, else the nearest
  /// earlier day's no more than [doubtfulMoveKeptDays] older, else
  /// today's; null without any.
  FigureOn? rateOn(
    String currency,
    DateTime day, {
    BoardSide side = BoardSide.buying,
  });

  /// [code]'s close for [day], by the same rule: that day's, else the
  /// nearest earlier day's no more than [doubtfulMoveKeptDays] older,
  /// else the latest kept; null without any.
  FigureOn? closeOn(String code, DateTime day);

  /// [minor] units of [currency] in whole NT$ at the buying rate for
  /// [day] ([rateOn]); null without one. There is no conversion at the
  /// rates map alone: a currency only the dated table still keeps would
  /// be valued apart from net worth.
  int? toHomeOn(int minor, String currency, DateTime day);

  /// What a [balance] of [currency] is worth in whole NT$ at the rates
  /// for [day] ([rateOn]): held at the buying rate, owed at the selling
  /// rate (core's `valuationSide`), the buying rate standing in for
  /// a selling rate not known; null without a rate.
  int? valueAtHomeOn(int balance, String currency, DateTime day);

  /// [amount] of [from] in the smallest unit of [to], through NT$ at the
  /// rates for [day] ([rateOn]); null without a rate for either.
  int? convertOn(int amount, String from, String to, DateTime day);
}

/// The rates, the day's changes and the quote days last fetched. Only
/// fetching new ones writes it; the screens see a [MarketDataReader].
final class MarketDataRepository implements MarketDataReader {
  MarketDataRepository({
    Map<String, double> rates = const {},
    Map<String, double> sellRates = const {},
    Map<String, double> moves = const {},
    this._quotedOn,
    Map<String, DateTime> quoteDays = const {},
    Set<String> typedQuotes = const {},
    MarketHistory? history,
    this._today,
  }) : _history = history ?? MarketHistory(),
       _typed = {...typedQuotes},
       _rates = {...rates},
       _sellRates = {...sellRates},
       _moves = {...moves},
       _quoteDays = {...quoteDays};

  /// The phone's today, when known: a day not before it is valued at the
  /// latest figure kept, as the board's day is Taipei's.
  final DateTime Function()? _today;

  final Map<String, double> _rates;
  final Map<String, double> _sellRates;
  final Map<String, double> _moves;
  DateTime? _quotedOn;
  final Map<String, DateTime> _quoteDays;
  final Set<String> _typed;
  MarketHistory _history;

  @override
  Set<String> get typedQuotes => Set.unmodifiable(_typed);

  @override
  DateTime? get quotedOn => _quotedOn;

  @override
  MarketHistory get history => _history;

  @override
  FigureOn? rateOn(
    String currency,
    DateTime day, {
    BoardSide side = BoardSide.buying,
  }) {
    final dated = switch (side) {
      BoardSide.buying => _history.buying,
      BoardSide.selling => _history.selling,
    };
    // A rate the last board no longer quotes is kept from the board it
    // was last on, and written on that board's day: today's
    // figure is of that day, not today's.
    final kept = dated.latestOf(currency);
    final board = dated.latestDay;
    return dated.on(
      currency,
      _asked(dated, currency, day),
      today: switch (side) {
        BoardSide.buying => _rates[currency],
        BoardSide.selling => _sellRates[currency],
      },
      todayOf: kept != null && board != null && kept.compareTo(board) < 0
          ? kept
          : null,
      earlierWithinDays: doubtfulMoveKeptDays,
    );
  }

  @override
  FigureOn? closeOn(String code, DateTime day) => _history.closes.on(
    code,
    _asked(_history.closes, code, day),
    earlierWithinDays: doubtfulMoveKeptDays,
  );

  /// The day [key]'s figure is looked up for when [day] is asked: [day],
  /// or, for the phone's today or later, the latest day kept when that
  /// is later. The board's and the exchanges' days are
  /// Taipei's: west of it, the phone's today may still be the day
  /// before the latest board, which the screens' today's worth is at.
  BusinessDate _asked(DatedFigures dated, String key, DateTime day) {
    final asked = BusinessDate.of(day);
    final today = _today?.call();
    if (today == null || day.isBefore(today)) return asked;
    final latest = dated.latestOf(key);
    return latest != null && latest.isAfter(asked) ? latest : asked;
  }

  @override
  int? toHomeOn(int minor, String currency, DateTime day) =>
      fx.atHome(minor, currency, rateOn(currency, day)?.figure);

  @override
  int? valueAtHomeOn(int balance, String currency, DateTime day) =>
      fx.valueAtHome(
        balance,
        currency,
        buying: rateOn(currency, day)?.figure,
        selling: rateOn(currency, day, side: BoardSide.selling)?.figure,
      );

  /// [from] at the board's buying rate (the bank buys it of you), into
  /// [to] at its selling rate (the bank sells it to you), the buying rate
  /// when no selling one is kept.
  @override
  int? convertOn(int amount, String from, String to, DateTime day) =>
      fx.convertThroughHome(
        amount,
        from,
        to,
        fromRate: rateOn(from, day)?.figure,
        intoRate:
            rateOn(to, day, side: BoardSide.selling)?.figure ??
            rateOn(to, day)?.figure,
      );

  @override
  Map<String, double> get rates => Map.unmodifiable(_rates);

  @override
  Map<String, double> get sellRates => Map.unmodifiable(_sellRates);

  @override
  Map<String, double> get moves => Map.unmodifiable(_moves);

  @override
  Map<String, DateTime> get quoteDays => Map.unmodifiable(_quoteDays);

  @override
  double? rateOf(String currency) => _rates[currency];

  @override
  double? moveOf(String code) => _moves[code];

  @override
  DateTime? olderQuote(String code) {
    final day = _quoteDays[code];
    final latest = _quotedOn;
    if (day == null || latest == null || !day.isBefore(latest)) return null;
    return day;
  }

  /// [moveOf] for the sum of the latest day: null for a close older than
  /// that day's, whose move was its own day's and no part of what the
  /// book moved on the latest.
  double? latestMoveOf(String code) =>
      olderQuote(code) == null ? moveOf(code) : null;

  /// How many days before the latest day [code]'s kept close is of; null
  /// when it is of that day ([olderQuote]).
  int? daysBehind(String code) => switch ((olderQuote(code), _quotedOn)) {
    (final day?, final latest?) => latest.difference(day).inDays,
    _ => null,
  };

  /// The day of [code]'s kept close: the latest day when not known apart.
  DateTime? quoteDayOf(String code) => _quoteDays[code] ?? _quotedOn;

  /// Takes everything fetched anew, in place of what was kept.
  void replace({
    required Map<String, double> rates,
    Map<String, double> sellRates = const {},
    required Map<String, double> moves,
    required DateTime? quotedOn,
    required Map<String, DateTime> quoteDays,
    Set<String> typedQuotes = const {},
    MarketHistory? history,
  }) {
    // Copied first: the maps given may be this repository's own.
    final (r, s, m, d, t) = (
      {...rates},
      {...sellRates},
      {...moves},
      {...quoteDays},
      {...typedQuotes},
    );
    _typed
      ..clear()
      ..addAll(t);
    _rates
      ..clear()
      ..addAll(r);
    _sellRates
      ..clear()
      ..addAll(s);
    _moves
      ..clear()
      ..addAll(m);
    _quoteDays
      ..clear()
      ..addAll(d);
    _quotedOn = quotedOn;
    _history = history ?? MarketHistory();
  }

  /// Takes what [other] holds, as when the book is read again.
  void replaceWith(MarketDataReader other) => replace(
    rates: other.rates,
    sellRates: other.sellRates,
    moves: other.moves,
    quotedOn: other.quotedOn,
    quoteDays: other.quoteDays,
    typedQuotes: other.typedQuotes,
    history: other.history,
  );
}
