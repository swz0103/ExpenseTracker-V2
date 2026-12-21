import 'dart:async' show FutureOr;
import 'dart:convert';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:domain/investments.dart'
    show DoubtedFigure, doubtsStanding, takesFetched;
import 'package:core/fx/dated_figures.dart'
    show DatedFigures, FoundOn, MarketHistory;
import 'package:market/market_data.dart';
import 'package:storage/storage.dart';

import 'market_rows.dart';
import '../models/models.dart';
import 'codec/market_days.dart';
import 'rate_board_note.dart';
import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';

/// The market rows' shelf: the last closes and rate board, and each
/// day's (D58).
const _market = marketShelf;

/// The rows of [rows] of the market's shelf that can be read: a close or
/// rate kept that cannot is fetched again, and noted.
Market readMarketRows(List<StoredRow>? rows) => readMarket(
  rows,
  report: (error, stack) =>
      ErrorLog.instance.record(ErrorSteps.marketRead, error, stack),
);

/// Keeps the market rows up to date (ARC-03): fetches the exchanges'
/// closes and 臺灣銀行's board through the gateway, weighs each figure
/// against the one kept (D95, D101), and writes what it takes into the
/// market rows beside the records, each day's too (D58). The data source
/// reads and writes the records; this only the market's shelf, through
/// the same store and only when no other isolate uses it ([_whenQuiet]).
final class MarketSync {
  MarketSync(
    this._store,
    this._gateway, {
    required this._whenQuiet,
    required this._clock,
  });

  final EncryptedDatabase _store;
  final MarketDataGateway? _gateway;

  /// Runs its work once no other isolate uses the store (the data
  /// source's).
  final Future<T> Function<T>(FutureOr<T> Function() then) _whenQuiet;
  final Clock _clock;

  DateTime _today() => _clock.today().asUtcMidnight;

  /// The market's day now, Taipei's (`marketDate`), as the gateway counts
  /// it: what a close is ahead of and fetched on, wherever the phone is
  /// (review 52 #6).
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
    final kept = readMarketRows(_store.rows(shelf: _market));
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
      final kept = readMarketRows(_store.rows(shelf: _market));
      final typed = {...kept.typed, code: (price: price, on: on)};
      return _store.write(
        (w) => w.put(_market, typedRow, typedJson(typed)),
        counts: false,
      );
    });
  }

  /// Fetches 臺灣銀行's board: each currency's spot buying and selling
  /// rate, a foreign balance's worth in NT$ (D59); whether any changed.
  Future<bool> refreshRates() async {
    final gateway = _gateway;
    if (gateway == null) return false;
    final board = boardOrNoted(await gateway.bankRates());
    if (board == null) return false;
    final quoted = <String, double>{};
    final quotedSelling = <String, double>{};
    for (final MapEntry(key: code, value: row) in board.rates.entries) {
      if (row.rateFor(BoardSide.buying) case final rate?) {
        quoted[code] = rate.numerator / rate.denominator;
      }
      if (row.rateFor(BoardSide.selling) case final rate?) {
        quotedSelling[code] = rate.numerator / rate.denominator;
      }
    }
    final boardDay = board.asOf.asUtcMidnight;
    return _whenQuiet(() {
      final kept = readMarketRows(_store.rows(shelf: _market));
      // A rate too far from the one kept is doubted (D95) unless there is
      // reason to take it (D101: found again, or the one kept old): the
      // one kept stays, the doubted one is kept to weigh the next fetch
      // by, and the doubt is noted; buying and selling alike (D59).
      final doubted = <String>{};
      final dated = datedOfMarket(kept);
      final days = MarketDayWrites(kept.history);
      final onBoard = BusinessDate.of(boardDay);
      (Map<String, double>, Map<String, DoubtedFigure>) sane(
        MarketSeries series,
        Map<String, double> quotes,
        Map<String, double> before,
        Map<String, DoubtedFigure> doubtedBefore,
      ) {
        final taken = <String, double>{};
        // As for closes: a doubt of a code not on this board is kept to
        // weigh its next fetch by (review 18), until it is too old to
        // (review 25).
        final held = doubtsStanding(doubtedBefore, boardDay);
        for (final MapEntry(key: code, value: rate) in quotes.entries) {
          final was = before[code];
          // Weighed against the rate kept for the board's day, or the
          // nearest day before it (D58), else the latest kept.
          final against = _weighedAgainst(
            series.of(dated),
            code,
            onBoard,
            latest: was,
            latestOn: kept.ratesOn,
          );
          if (takesFetched(
            kept: against.figure,
            fetched: rate,
            keptDaysAgo: switch (against.on) {
              final on? => boardDay.difference(on).inDays,
              null => null,
            },
            doubtedBefore: held[code]?.figure,
          )) {
            taken[code] = rate;
            held.remove(code);
            // Kept for the board's day (D58); the rate it replaces is
            // kept for its own day first.
            days.keep(
              series,
              code,
              onBoard,
              rate,
              kept: was,
              keptOn: switch (kept.ratesOn) {
                final on? => BusinessDate.of(on),
                null => null,
              },
            );
          } else {
            doubted.add(code);
            if (rate.isFinite && rate > 0) {
              held[code] = (figure: rate, day: boardDay);
            }
            if (was != null) taken[code] = was;
          }
        }
        return (taken, held);
      }

      final (fetched, heldBuying) = sane(
        MarketSeries.buying,
        quoted,
        kept.rates,
        kept.doubtedRates,
      );
      final (selling, heldSelling) = sane(
        MarketSeries.selling,
        quotedSelling,
        kept.sellRates,
        kept.doubtedSellRates,
      );
      doubtfulRates = List.unmodifiable(doubted);
      if (doubted.isNotEmpty) {
        ErrorLog.instance.record(
          ErrorSteps.doubtfulQuote,
          StateError('${doubted.length} rates set aside'),
        );
      }
      final keptDays = carryLeftOut(
        kept,
        quoted,
        quotedSelling,
        fetched,
        selling,
      );
      final ratesMoved =
          !mapEquals(fetched, kept.rates) ||
          !mapEquals(selling, kept.sellRates);
      final dayRows = days.rows;
      if (fetched.isEmpty ||
          (!ratesMoved &&
              dayRows.isEmpty &&
              mapEquals(heldBuying, kept.doubtedRates) &&
              mapEquals(heldSelling, kept.doubtedSellRates))) {
        return false;
      }
      // Fetched, not changed by the person: no new backup is due for it.
      // The board's day moves only with a rate taken: the day the rates
      // kept are of.
      // Each day's rates beside them (D58), in the same write.
      _store.write((w) {
        w.put(
          _market,
          'rates',
          jsonEncode({
            'asOf': ratesMoved || kept.ratesOn == null
                ? '${board.asOf}'
                : '${BusinessDate.of(kept.ratesOn!)}',
            'rates': fetched,
            'sell': selling,
            if (keptDays.isNotEmpty) 'days': keptDays,
            ..._doubtsJson('doubted', heldBuying),
            ..._doubtsJson('doubtedSell', heldSelling),
          }),
        );
        dayRows.forEach((id, body) => w.put(_market, id, body));
      }, counts: false);
      return ratesMoved;
    });
  }

  /// What a figure fetched for [day] is weighed against (D95, D101):
  /// the one [dated] keeps for that day or the nearest day before it
  /// (D58), with its day, else the [latest] kept, of [latestOn]; and the
  /// day after whose splits it is a price of the shares before
  /// (`sharesAfter`): its own day, or, fetched on a later day as
  /// [fetched] names it, the day before that (D123).
  static ({double? figure, DateTime? on, DateTime? sharesAfter})
  _weighedAgainst(
    DatedFigures dated,
    String key,
    BusinessDate day, {
    required double? latest,
    required DateTime? latestOn,
    Map<BusinessDate, BusinessDate> fetched = const {},
  }) => switch (dated.on(key, day)) {
    (
      :final figure,
      of: final of?,
      found: FoundOn.theDay || FoundOn.earlierDay,
    ) =>
      (
        figure: figure,
        on: of.asUtcMidnight,
        sharesAfter: switch (fetched[of]) {
          final later? => later.addDays(-1).asUtcMidnight,
          null => of.asUtcMidnight,
        },
      ),
    _ => (figure: latest, on: latestOn, sharesAfter: latestOn),
  };

  /// The codes the last [refreshQuotes] found no close for, with none
  /// kept from before: quoted by neither exchange. One with a close kept
  /// that was not traded today is not among them: the kept one stands.
  List<String> unquoted = const [];

  /// Whether the last [refreshQuotes] could not reach or read an
  /// exchange for some code: the closes kept stand (review 52 #5).
  bool exchangesUnreachable = false;

  /// No splits, stock dividends or reductions after any day: shares as
  /// they were (the default of [refreshQuotes] and [keepPastCloses]).
  static double? neverReshaped(String code, DateTime? day) => null;

  /// [doubts] as kept in a market row: the figures under [field], their
  /// days under [field]`On` (marketFrom); nothing when there are none.
  static Map<String, Object> _doubtsJson(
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

  /// The codes whose close the last [refreshQuotes] doubted (D95): more
  /// than `doubtfulMoveFactor` times away from the one kept. The one kept
  /// stays, with its day, so the holding shows its older close.
  List<String> doubtfulCloses = const [];

  /// The currencies whose rate the last [refreshRates] doubted (D95); the
  /// rate kept stays.
  List<String> doubtfulRates = const [];

  /// The latest close of [code] from [gateway], TWSE first, or null when
  /// none is found; [prices] are the closes kept from before. `failed`
  /// when an exchange's list could not be had, rather than having
  /// no close of it (review 52 #5).
  Future<({StockClose? close, bool failed})> _closeOf(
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
      // Still no close, or only an old one: TWSE's quote board, the
      // second layer. A close it gives over an exchange's is taken only
      // when newer and near it ([boardAgrees]); the doubt rules then
      // weigh it against the one kept like any other (D95).
      if (result.value == null || result.state == MarketState.stale) {
        final board = await gateway.misClose(code);
        final official = result.value;
        final live = board.value;
        if (live != null && (official == null || boardAgrees(live, official))) {
          result = board;
        }
      }
      return (close: result.value, failed: result.value == null && failed);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.closingPrice, error, stack);
      return (close: null, failed: true);
    }
  }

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
  /// not) for the past days the dated table lacks (N3, D58): only days
  /// before the latest close kept, each taken by the doubt rules
  /// (`MarketDayWrites.fillPastCloses`), as fetched today (D123). Nothing
  /// for a code with no close kept. Whether any was kept.
  Future<bool> keepPastCloses(
    String code,
    Iterable<(DateTime, double)> closes, {
    double? Function(String code, DateTime? day) reshapedBy = neverReshaped,
  }) async {
    final kept = await _whenQuiet(
      () => readMarketRows(_store.rows(shelf: _market)),
    );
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
  /// multiplied its shares, null for none (D101).
  Future<bool> refreshQuotes(
    Iterable<String> codes, {
    double? Function(String code, DateTime? day) reshapedBy = neverReshaped,
  }) async {
    final gateway = _gateway;
    if (gateway == null) return false;
    final kept = await _whenQuiet(
      () => readMarketRows(_store.rows(shelf: _market)),
    );
    final prices = {...kept.prices};
    final moves = {...kept.moves};
    final names = {...kept.names};
    final days = {...kept.days};
    final dated = datedOfMarket(kept).closes;
    final closesByDay = MarketDayWrites(kept.history);
    final today = _today();
    // The market's day: a close is ahead of Taipei's today, not the
    // phone's, so one fetched abroad west of Taipei is not refused.
    final marketToday = _marketDay().asUtcMidnight;
    // A doubt too old to weigh a fetch by is let go of (review 25).
    final doubtedBefore = doubtsStanding(kept.doubtedCloses, today);
    var quotedOn = kept.quotedOn;
    var changed = doubtedBefore.length != kept.doubtedCloses.length;
    final missed = <String>[];
    final doubted = <String>[];
    var offline = false;
    // Every code asked at once: the exchanges' day lists are fetched once
    // and shared, and a code looked for on TPEx or in the month report
    // does not hold up the others.
    final asked = codes.toList();
    final closes = await Future.wait([
      for (final code in asked) _closeOf(gateway, code, prices),
    ]);
    for (final (i, code) in asked.indexed) {
      final (:close, :failed) = closes[i];
      final price = close == null ? null : parseDecimal(close.decimalPrice);
      if (close == null || price == null) {
        // The exchanges out of reach: said once for all, not per code.
        // No trade today with a close kept: the kept one stands, nothing
        // to say. Only a code with neither is not found (review 52 #5).
        if (failed) {
          offline = true;
        } else if (!prices.containsKey(code)) {
          missed.add(code);
        }
        continue;
      }
      final day = close.asOf.asUtcMidnight;
      // A close dated after today is no close; one too far from the one
      // kept is doubted (D95). Either way the one kept stays, with its
      // day, and the day the holdings are quoted on does not move for it.
      if (day.isAfter(marketToday)) {
        missed.add(code);
        continue;
      }
      final keptOn = days[code];
      // Weighed against the close kept for its day, or the nearest day
      // before it (D58), else the latest kept.
      final against = _weighedAgainst(
        dated,
        code,
        BusinessDate.of(day),
        latest: prices[code],
        latestOn: keptOn,
        fetched: kept.history.closesFetched[code] ?? const {},
      );
      if (!takesFetched(
        kept: against.figure,
        fetched: price,
        keptDaysAgo: switch (against.on) {
          final on? => day.difference(on).inDays,
          null => null,
        },
        doubtedBefore: doubtedBefore[code]?.figure,
        reshapedBy: reshapedBy(code, against.sharesAfter),
      )) {
        doubted.add(code);
        // Kept to weigh the next fetch by (D101), with its day.
        final doubt = (figure: price, day: day);
        if (doubtedBefore[code] != doubt && price.isFinite && price > 0) {
          doubtedBefore[code] = doubt;
          changed = true;
        }
        continue;
      }
      if (doubtedBefore.remove(code) != null) changed = true;
      // Kept for its day (D58); the close it replaces is kept for its own
      // day first.
      closesByDay.keep(
        MarketSeries.closes,
        code,
        BusinessDate.of(day),
        price,
        kept: prices[code],
        keptOn: keptOn == null ? null : BusinessDate.of(keptOn),
        fetchedOn: BusinessDate.of(marketToday),
      );
      if (quotedOn == null || day.isAfter(quotedOn)) {
        quotedOn = day;
        changed = true;
      }
      if (days[code] != day) {
        days[code] = day;
        changed = true;
      }
      final move = parseDecimal(close.decimalChange ?? '');
      final name = close.name;
      if (prices[code] == price &&
          moves[code] == move &&
          (name == null || names[code] == name)) {
        continue;
      }
      prices[code] = price;
      if (move == null) {
        moves.remove(code);
      } else {
        moves[code] = move;
      }
      if (name != null) names[code] = name;
      changed = true;
    }
    unquoted = List.unmodifiable(missed);
    exchangesUnreachable = offline;
    doubtfulCloses = List.unmodifiable(doubted);
    if (doubted.isNotEmpty) {
      ErrorLog.instance.record(
        ErrorSteps.doubtfulQuote,
        StateError('${doubted.length} closes set aside'),
      );
    }
    // A day kept from before that is after today (written by an earlier
    // version) is let go of: the holdings are quoted on no day ahead.
    if (quotedOn != null && quotedOn.isAfter(marketToday)) {
      quotedOn = null;
      for (final day in days.values) {
        if (!day.isAfter(marketToday) &&
            (quotedOn == null || day.isAfter(quotedOn))) {
          quotedOn = day;
        }
      }
      changed = true;
    }
    final typed = typedLeft(kept.typed, prices, days);
    final typedGone = typed.length != kept.typed.length;
    if (typedGone) changed = true;
    final dayRows = closesByDay.rows;
    if (changed || dayRows.isNotEmpty) {
      await _whenQuiet(
        () => _store.write((w) {
          if (typedGone) w.put(_market, typedRow, typedJson(typed));
          // Each day's closes beside them (D58), in the same write, over
          // the rows as kept now: a board kept since this read stays.
          closesByDay
              .rowsOver((id) => _store.row(_market, id)?.body, {
                MarketSeries.closes,
              })
              .forEach((id, body) => w.put(_market, id, body));
          w.put(
            _market,
            'quotes',
            jsonEncode({
              'prices': prices,
              'moves': moves,
              'names': names,
              'days': {
                for (final MapEntry(:key, :value) in days.entries)
                  key: value.toIso8601String(),
              },
              'on': ?quotedOn?.toIso8601String(),
              ..._doubtsJson('doubted', doubtedBefore),
            }),
          );
        }, counts: false),
      );
    }
    return changed;
  }
}
