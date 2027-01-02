import 'dart:async' show FutureOr;

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:core/fx/dated_figures.dart' show MarketHistory;
import 'package:market/market_data.dart';
import 'package:storage/storage.dart';

import 'market_rows.dart';
import '../models/models.dart';
import 'codec/market_days.dart';
import 'fetched_figures.dart';
import 'rate_board_note.dart';
import '../app_holidays.dart';
import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';

/// The market rows' shelf: the last closes and rate board, and each
/// day's.
const _market = marketShelf;

/// The rows of [rows] of the market's shelf that can be read: a close or
/// rate kept that cannot is fetched again, and noted.
Market readMarketRows(List<StoredRow>? rows) => readMarket(
  rows,
  report: (error, stack) =>
      ErrorLog.instance.record(ErrorSteps.marketRead, error, stack),
);

/// The quote board's last answer for a stock since a session ended: when
/// it came (`at`) and how many more times the board may be asked for the
/// session's close (`left`), none once it had it.
typedef BoardAnswer = ({int left, DateTime at});

/// Remembers the quote board's answers since a session ended, so a stock is
/// not asked for at every look ([MarketSync.boardAsks]).
abstract interface class BoardAnswers {
  /// The board's last answer for [code] since [session] ended; null when it
  /// has given none.
  BoardAnswer? answerOf(String code, BusinessDate session);

  /// Keeps [answers], by code, as the last ones since [session] ended;
  /// those of an earlier session are let go of.
  void answered(Map<String, BoardAnswer> answers, BusinessDate session);
}

/// What the day lists have of a stock: its close, null for none, and
/// whether a list could not be had.
typedef _Found = ({StockClose? close, bool failed});

/// Keeps the market rows up to date: fetches the exchanges'
/// closes and the day's exchange rates through the gateway, weighs each figure
/// against the one kept, and writes what it takes into the
/// market rows beside the records, each day's too. The data source
/// reads and writes the records; this only the market's shelf, through
/// the same store and only when no other isolate uses it ([_whenQuiet]).
final class MarketSync {
  MarketSync(
    this._store,
    this._gateway, {
    required this._whenQuiet,
    required this._clock,
    this._answers,
  });

  final EncryptedDatabase _store;
  final MarketDataGateway? _gateway;

  /// Runs its work once no other isolate uses the store (the data
  /// source's).
  final Future<T> Function<T>(FutureOr<T> Function() then) _whenQuiet;
  final Clock _clock;

  /// The quote board's answers since the last session; none remembered
  /// without one, and each late stock asked for at every refresh.
  final BoardAnswers? _answers;

  DateTime _today() => _clock.today().asUtcMidnight;

  /// The market's day now, Taipei's (`marketDate`), as the gateway counts
  /// it: what a close is ahead of and fetched on, wherever the phone is.
  BusinessDate _marketDay() => marketDate(_clock.now().value);

  /// The closes and board last fetched, for `HoldingCommands.setMarket`.
  ({
    List<Holding> holdings,
    Map<String, double> moves,
    Map<String, double> rates,
    Map<String, double> sellRates,
    DateTime? quotedOn,
    Map<String, DateTime> days,
    Set<String> typed,
    MarketHistory history,
  })
  market() {
    final kept = readMarketRows(marketRowsOf(_store));
    return (
      holdings: holdingsOf(kept),
      moves: movesOf(kept),
      rates: kept.rates,
      sellRates: kept.sellRates,
      quotedOn: kept.quotedOn,
      days: quoteDaysOf(kept),
      typed: typedCodesOf(kept),
      history: datedOfMarket(kept),
    );
  }

  /// Keeps [price], typed by hand, as [code]'s close for the market's
  /// today until a fetched close replaces it (`typedLeft`); the doubt
  /// rules do not weigh it. Throws for a price not positive.
  Future<void> typeClose(String code, double price) async {
    if (!price.isFinite || price <= 0) {
      throw ArgumentError.value(price, 'price', 'Not a price');
    }
    final on = _marketDay().asUtcMidnight;
    await _whenQuiet(() {
      final kept = readMarketRows(marketRowsOf(_store));
      final typed = {...kept.typed, code: (price: price, on: on)};
      return _store.write(
        (w) => w.put(typedShelf, typedRow, typedJson(typed)),
        counts: false,
      );
    });
  }

  /// Fetches the day's rates, a foreign balance's worth in NT$; whether
  /// any changed. The sources give one rate for each currency, the middle
  /// one: it is kept both as what a bank pays and as what it asks, the
  /// two a book kept from a bank's board, so what is held and what
  /// is owed are valued alike from now on.
  Future<bool> refreshRates() async {
    final gateway = _gateway;
    if (gateway == null) return false;
    final board = boardOrNoted(await gateway.rates());
    if (board == null) return false;
    return _whenQuiet(() {
      final kept = readMarketRows(marketRowsOf(_store));
      final fetched = FetchedRates(kept, board);
      doubtfulRates = List.unmodifiable(fetched.doubted);
      _noteDoubted(fetched.doubted.length, 'rates');
      if (!fetched.changed) return false;
      // Fetched, not changed by the person: no new backup is due for it.
      // Each day's rates beside them, in the same write.
      _store.write((w) {
        w.put(_market, 'rates', fetched.ratesRow);
        fetched.dayRows.forEach((id, body) => w.put(_market, id, body));
      }, counts: false);
      return fetched.moved;
    });
  }

  void _noteDoubted(int count, String what) {
    if (count == 0) return;
    ErrorLog.instance.record(
      ErrorSteps.doubtfulQuote,
      // Exception to error data: how many, and this file's own word.
      StateError('$count $what set aside'),
    );
  }

  /// The codes the last [refreshQuotes] found no close for, with none
  /// kept from before: quoted by neither exchange. One with a close kept
  /// that was not traded today is not among them: the kept one stands.
  List<String> unquoted = const [];

  /// Whether the last [refreshQuotes] could not reach or read an
  /// exchange for some code: the closes kept stand.
  bool exchangesUnreachable = false;

  /// No splits, stock dividends or reductions after any day: shares as
  /// they were (the default of [refreshQuotes] and [keepPastCloses]).
  static double? neverReshaped(String code, DateTime? day) => null;

  /// The codes whose close the last [refreshQuotes] doubted: more
  /// than `doubtfulMoveFactor` times away from the one kept. The one kept
  /// stays, with its day, so the holding shows its older close.
  List<String> doubtfulCloses = const [];

  /// The currencies whose rate the last [refreshRates] doubted; the
  /// rate kept stays.
  List<String> doubtfulRates = const [];

  /// The close of [code] in the exchanges' day lists of [gateway], TWSE's
  /// first, or null when neither has one; [prices] are the closes kept
  /// from before. `failed` when an exchange's list could not be had,
  /// rather than having no close of it.
  Future<_Found> _listedCloseOf(
    MarketDataGateway gateway,
    String code,
    Map<String, double> prices,
  ) async {
    try {
      var result = await gateway.stockClose(Listing(code));
      var failed = result.unreached;
      if (result.state == MarketState.missing) {
        result = await gateway.stockClose(Listing(code, market: Exchange.tpex));
        failed = result.unreached;
      }
      // Not traded on the day, or left out of the day's list, and no
      // close kept from before: the last close in TWSE's month report.
      if (result.value == null && !prices.containsKey(code)) {
        final fallback = await gateway.listedHistoryClose(code);
        if (fallback.value != null) result = fallback;
      }
      return (close: result.value, failed: failed);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.closingPrice, error, stack);
      return (close: null, failed: true);
    }
  }

  /// The quote board's closes of the stocks of [found] that neither the
  /// day lists nor the [days] kept have a close of [session] for, by code:
  /// the second layer. TWSE's list of a day comes out the next morning, so
  /// most evenings this is what has the day's closes of listed stocks.
  /// A stock the board answered for is asked for again only as [boardAsks]
  /// says; one it could not be reached for, at the next refresh.
  Future<Map<String, StockClose>> _boardCloses(
    MarketDataGateway gateway,
    Map<String, _Found> found, {
    required BusinessDate session,
    required Map<String, DateTime> days,
  }) async {
    final now = _clock.now().value;
    final late = [
      for (final MapEntry(key: code, value: (:close, failed: _))
          in found.entries)
        if (!_isOf(session, close?.asOf, days[code]) &&
            _mayAsk(_answers?.answerOf(code, session), now))
          code,
    ];
    if (late.isEmpty) return const {};
    try {
      final board = await gateway.boardCloses(late);
      _answers?.answered({
        for (final MapEntry(key: code, value: result) in board.entries)
          if (!result.unreached)
            code: (
              left: _noMoreToAsk(result, session)
                  ? 0
                  : (_answers.answerOf(code, session)?.left ?? boardAsks) - 1,
              at: now,
            ),
      }, session);
      return {
        for (final MapEntry(key: code, value: result) in board.entries)
          code: ?result.value,
      };
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.closingPrice, error, stack);
      return const {};
    }
  }

  /// How many times a session the board is asked for a stock it has no
  /// close of that session for, and how long apart at least. Right after
  /// the close its figures may still be of the day before, or a stock may
  /// have no last trade yet; a session called off, or a stock not traded
  /// in it, never has one, and is asked for no further.
  static const boardAsks = 3;
  static const boardAskGap = Duration(hours: 1);

  /// Whether the board may be asked at [now] for a stock it gave [last]
  /// for. The clock may have been set back since: how far apart the two
  /// are, either way.
  static bool _mayAsk(BoardAnswer? last, DateTime now) =>
      last == null ||
      (last.left > 0 && now.difference(last.at).abs() >= boardAskGap);

  /// Whether [result] leaves nothing to ask the board for after [session]:
  /// it has that session's close, taken or not, or the stock is none of the
  /// exchanges'.
  static bool _noMoreToAsk(
    MarketResult<StockClose> result,
    BusinessDate session,
  ) =>
      result.state == MarketState.unsupported ||
      _isOf(session, result.value?.asOf, null);

  /// Whether a close of [listed]'s day, or the one [kept], is of [session]
  /// or later: none is missing.
  static bool _isOf(
    BusinessDate session,
    BusinessDate? listed,
    DateTime? kept,
  ) =>
      (listed != null && listed.compareTo(session) >= 0) ||
      (kept != null && BusinessDate.of(kept).compareTo(session) >= 0);

  /// How far the quote board's close may stand from an exchange's older
  /// one and still be taken over it: 15%, as the first version of the
  /// app weighed the two (`mergePriceSources`).
  static const boardTolerance = 0.15;

  /// Whether the quote board's [live] close may stand in for an
  /// exchange's older [official] one: dated after it, and within
  /// [boardTolerance] of it. Otherwise the exchange's stands.
  static bool boardAgrees(StockClose live, StockClose official) {
    if (live.asOf.compareTo(official.asOf) <= 0) return false;
    final a = parseDecimal(live.decimalPrice);
    final b = parseDecimal(official.decimalPrice);
    if (a == null || b == null || b <= 0) return false;
    return (a - b).abs() / b <= boardTolerance;
  }

  /// Keeps the closes of [code] a month report gave ([closes], oldest or
  /// not) for the past days the dated table lacks: only days
  /// before the latest close kept, each taken by the doubt rules
  /// (`MarketDayWrites.fillPastCloses`), as fetched today. Nothing
  /// for a code with no close kept. Whether any was kept.
  Future<bool> keepPastCloses(
    String code,
    Iterable<(DateTime, double)> closes, {
    double? Function(String code, DateTime? day) reshapedBy = neverReshaped,
  }) async {
    final kept = await _whenQuiet(() => readMarketRows(marketRowsOf(_store)));
    final latest = kept.days[code];
    if (latest == null) return false;
    final writes = MarketDayWrites(datedOfMarket(kept));
    final count = writes.fillPastCloses(
      code,
      [for (final (day, close) in closes) (BusinessDate.of(day), close)],
      before: BusinessDate.of(latest),
      fetchedOn: _marketDay(),
      reshapedBy: (day) => reshapedBy(code, day),
    );
    final rows = writes.rows;
    if (count == 0 || rows.isEmpty) return false;
    await _whenQuiet(
      () => _store.write(
        (w) => writes
            .rowsOver((id) => _store.row(_market, id)?.body, {
              MarketSeries.closes,
            })
            .forEach((id, body) => w.put(_market, id, body)),
        counts: false,
      ),
    );
    return true;
  }

  /// Fetches the latest close of each of [codes], for the holdings' value;
  /// one not found on TWSE is tried on TPEx. Returns whether any price
  /// changed. [reshapedBy] tells how many times the splits, stock
  /// dividends and reductions the book holds of a stock after a day
  /// multiplied its shares, null for none.
  Future<bool> refreshQuotes(
    Iterable<String> codes, {
    double? Function(String code, DateTime? day) reshapedBy = neverReshaped,
  }) async {
    final gateway = _gateway;
    if (gateway == null) return false;
    final kept = await _whenQuiet(() => readMarketRows(marketRowsOf(_store)));
    final fetched = FetchedCloses(
      kept,
      today: _today(),
      marketToday: _marketDay().asUtcMidnight,
      reshapedBy: reshapedBy,
    );
    // Every code asked at once: the exchanges' day lists are fetched once
    // and shared, and a code looked for on TPEx or in the month report
    // does not hold up the others.
    final asked = codes.toList();
    final lists = await Future.wait([
      for (final code in asked) _listedCloseOf(gateway, code, kept.prices),
    ]);
    final found = {for (final (i, code) in asked.indexed) code: lists[i]};
    // The day every close should be of, by the exchanges' days off.
    final session = lastSession(_clock.now().value, AppHolidays.market);
    final board = await _boardCloses(
      gateway,
      found,
      session: session,
      days: kept.days,
    );
    for (final MapEntry(key: code, value: (:close, :failed)) in found.entries) {
      // The board's close is taken over an exchange's only when newer and
      // near it ([boardAgrees]); the doubt rules then weigh it against the
      // one kept like any other.
      final live = board[code];
      final taken = live != null && (close == null || boardAgrees(live, close))
          ? live
          : close;
      fetched.take(code, taken, failed: taken == null && failed);
    }
    fetched.settled();
    unquoted = List.unmodifiable(fetched.missed);
    exchangesUnreachable = fetched.offline;
    doubtfulCloses = List.unmodifiable(fetched.doubted);
    _noteDoubted(fetched.doubted.length, 'closes');
    if (fetched.changed || fetched.byDay.rows.isNotEmpty) {
      await _whenQuiet(() => _store.write(_closesInto(fetched), counts: false));
    }
    return fetched.changed;
  }

  /// Writes the latest closes of [fetched], each day's beside them in the
  /// same write, over the rows as kept now: a board kept since this read
  /// stays.
  void Function(RowWriter w) _closesInto(FetchedCloses fetched) => (w) {
    if (fetched.typedGone) {
      w.put(typedShelf, typedRow, typedJson(fetched.typed));
    }
    fetched.byDay
        .rowsOver((id) => _store.row(_market, id)?.body, {MarketSeries.closes})
        .forEach((id, body) => w.put(_market, id, body));
    w.put(_market, 'quotes', fetched.quotesRow);
  };
}
