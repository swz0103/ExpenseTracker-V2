import 'package:core/foundation_values.dart' show YearMonth;

import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:market/market_data.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/platform/sync_job.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/repositories/market_data_repository.dart'
    show TypesCloses;
import '../../../core/ledger/persistence/sql_ledger_data_source.dart';
import '../../../core/messages/market_messages.dart';
import 'price_months.dart';

import 'package:core/time/utc_days.dart';

/// Closing prices and exchange rates for a ledger, fetched at most every
/// [MarketDataGateway.refreshGap]: when the ledger opens, when the app comes back, and at
/// once when a stock without a close is bought, or the first account in
/// another currency is kept. A stock the exchanges do not quote is named
/// rather than left to look like it has a value. Only what the ledger
/// needs is asked: no stock list without shares held, and 臺灣銀行's rates
/// only while an account is kept in another currency ([_ratesWanted]),
/// as docs/privacy.md says (review 120, HIGH-1).
final class MarketFeed extends SyncJob implements PriceHistory, TypesCloses {
  /// Fetches for the ledger whose [_holdings] it reads and sets with
  /// [_commands], and whose [_changes] tell it a new stock was bought;
  /// [_ratesWanted] says, each time, whether it keeps an account in
  /// another currency.
  MarketFeed(
    this._source, {
    required this._changes,
    required this._holdings,
    required this._commands,
    required this._today,
    required this._ratesWanted,
    super.clock,
    this.kept,
  }) : super('收盤價與匯率', gap: MarketDataGateway.refreshGap) {
    _changes.addListener(_changed);
  }

  final SqlLedgerDataSource _source;
  final Listenable _changes;
  final HoldingReader _holdings;
  final HoldingCommands _commands;

  /// Whether the ledger keeps an account in another currency: the bank's
  /// rates are fetched only then.
  final bool Function() _ratesWanted;

  /// Whether the last fetch asked for the rates, so the first account in
  /// another currency has them at once.
  var _ratesAsked = false;

  /// The ledger's today, read each time.
  final DateTime Function() _today;

  /// Where finished months of daily closes are kept, sealed, so a
  /// holding's chart asks the exchanges only for what it has not seen;
  /// none in tests.
  final PriceMonths? kept;

  /// Each code's months of closes, by `yyyy-mm`: those [kept] and those
  /// read this run.
  final _months = <String, Map<String, List<(DateTime, double)>>>{};

  /// Each code's month figures from TWSE's year report, by `yyyy-mm`:
  /// drawn where a month's days are not yet read, never a close (D137).
  final _figures = <String, Map<String, double>>{};

  /// Each code's months, by `yyyy-mm`, its year report answered with no
  /// trade: that report is not asked for them again (review 72 #3).
  final _noTrade = <String, Set<String>>{};

  /// [kept] read into [_months], [_figures], [_noTrade] and [_otc], once.
  Future<void>? _loaded;

  Future<void> _load() async {
    final codes = await kept?.read() ?? const <String, CodeMonths>{};
    for (final MapEntry(:key, :value) in codes.entries) {
      _months.putIfAbsent(key, () => {...value.months});
      _figures.putIfAbsent(key, () => {...value.figures});
      _noTrade.putIfAbsent(key, () => {...value.noTrade});
      if (value.otc) _otc.add(key);
    }
  }

  /// Codes found on TPEx rather than TWSE.
  final _otc = <String>{};

  /// The codes held at the last fetch, so a new one is fetched at once.
  var _asked = <String>{};

  Set<String> get _held => {
    for (final h in _holdings.all)
      if (h.shares > 0) h.code,
  };

  /// A change came while a fetch was under way: looked at again once it
  /// ends, since that fetch read the ledger before it (review 124 LOW-3).
  var _pending = false;

  var _disposed = false;

  void _changed() {
    if (_disposed) return;
    final held = _held;
    final fresh = held.difference(_asked).where((c) => !_holdings.hasQuote(c));
    final rates = !_ratesAsked && _ratesWanted();
    if (fresh.isEmpty && !rates) return;
    if (busy) {
      _pending = true;
    } else {
      refresh(force: true).ignore();
    }
  }

  @override
  Future<void> refresh({bool force = false}) async {
    await attempt(force: force, _fetch);
    if (_pending && !busy) {
      _pending = false;
      _changed();
    }
  }

  Future<String?> _fetch() async {
    final codes = _held;
    _asked = codes;
    final wantsRates = _ratesAsked = _ratesWanted();
    // Closes and rates come from different places: asked side by side;
    // none of the closes without shares held (no list is fetched for no
    // code), none of the rates without an account in another currency.
    final (quotes, rates) = await (
      _source.refreshQuotes(codes, reshapedBy: _holdings.reshapedBy),
      wantsRates ? _source.refreshRates() : Future.value(false),
    ).wait;
    if (quotes || rates) _publish();
    return marketProblem(
      missed: _source.unquoted,
      offline: _source.exchangesUnreachable,
      // A rate doubted by a fetch before the last account in another
      // currency went is no longer this ledger's problem (review 124
      // LOW-3).
      doubted: [
        ..._source.doubtfulCloses,
        if (wantsRates) ..._source.doubtfulRates,
      ],
    );
  }

  /// What the book keeps of the market, given to the ledger.
  void _publish() {
    final market = _source.market();
    _commands.setMarket(
      holdings: market.holdings,
      moves: market.moves,
      rates: market.rates,
      sellRates: market.sellRates,
      quotedOn: market.quotedOn,
      quoteDays: market.days,
      typedQuotes: market.typed,
      history: market.history,
    );
  }

  /// Keeps [price], typed by hand, as [code]'s price
  /// (`MarketSync.typeClose`), and gives the ledger the market anew.
  @override
  Future<void> typeClose(String code, double price) async {
    await _source.typeClose(code, price);
    if (!_disposed) _publish();
  }

  /// The newest months a chart reads day by day before any older one;
  /// the older months are drawn first from TWSE's year report, one
  /// request a year, as one figure a month (D137).
  static const dailyMonths = 3;

  /// [code]'s closes from [from] to today, oldest first, for its chart.
  ///
  /// What is kept on the phone is drawn first ([onPartial]); then, newest
  /// first: the last [dailyMonths] months day by day (TWSE's month
  /// report, or TPEx's for a stock traded over the counter); then each
  /// older year not yet seen from TWSE's year report, as one point a
  /// month at the month's start: its weighted average price, the one
  /// figure that report gives (it has no month's close); then the older
  /// months day by day, each replacing its month's figure. So a chart
  /// back five years is drawn whole after a dozen requests, not sixty.
  ///
  /// A month's figure is only drawn: it is never a close, and never
  /// reaches the dated table net worth reads. The days fetched are kept
  /// there (`keepPastCloses`, N3), so a past day's net worth has its
  /// close without waiting for daily fetches.
  ///
  /// Months before this one, and their figures, are kept ([kept]) once
  /// read; this month is asked again (the gateway keeps it for 20
  /// minutes). Requests go one at a time per exchange (the gateway paces
  /// them); at the first that cannot be read the run stops, and the rest
  /// are left to be asked next time (review 52 #4). A month is kept empty
  /// only when both exchanges said they have no trade of it; one kept
  /// empty is asked again once a run.
  ///
  /// Each request names [code] to the exchange (TWSE or TPEx), as their
  /// month and year reports are per stock; the day lists the prices come
  /// from are one for all.
  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    final gateway = _source.gateway;
    if (gateway == null) return PriceLine.none;
    await (_loaded ??= _load());
    final kept = _months[code] ??= {};
    final figures = _figures[code] ??= {};
    final noTrade = _noTrade[code] ??= {};
    final last = monthStart(_today());
    final months = monthStarts(from, last).toList();
    final newest = months.reversed.toList();
    // This run's months of days, this month's among them.
    final read = <String, List<(DateTime, double)>>{};
    String keyOf(DateTime month) => YearMonth.of(month).toString();
    PriceLine line() {
      final points = <(DateTime, double)>[];
      final averages = <DateTime>{};
      for (final month in months) {
        final key = keyOf(month);
        if (read[key] ?? (month == last ? null : kept[key]) case final days?) {
          points.addAll(days);
        } else if (figures[key] case final figure?) {
          points.add((month, figure));
          averages.add(month);
        }
      }
      return PriceLine(points, averages: averages);
    }

    var changed = false;

    /// Reads [month] day by day, kept or fetched; false when it could
    /// not be read.
    Future<bool> daily(DateTime month) async {
      final key = keyOf(month);
      final current = month == last;
      var days = current ? null : kept[key];
      // An empty month kept is asked again once a run: an older version
      // kept a busy reply as one (review 52 #3); not one the year report
      // found with no trade (review 98, R98-5). Kept empty, both exchanges
      // were asked (`_fetchMonth`), so the mark is then trusted.
      if (days != null &&
          days.isEmpty &&
          !noTrade.contains(key) &&
          _rechecked.add('$code $key')) {
        days = null;
      }
      if (days == null) {
        days = await _fetchMonth(gateway, code, month.year, month.month);
        if (days == null) return false;
        if (!current) {
          kept[key] = days;
          changed = true;
        }
        // Days found: the month had trade after all, on the exchange the
        // year report does not cover (TPEx), so its mark goes (review 108,
        // R108-1).
        if (days.isNotEmpty && noTrade.remove(key)) changed = true;
        read[key] = days;
        onPartial?.call(line());
      }
      read[key] = days;
      return true;
    }

    onPartial?.call(line());
    var going = true;
    for (final month in newest.take(dailyMonths)) {
      if (!(going = await daily(month))) break;
    }
    // The older years, a request each, where a month has neither its
    // days nor its figure, nor was found with no trade; TWSE's alone has a
    // year report.
    final older = newest.skip(dailyMonths).map(keyOf).toSet();
    final years = <int>{
      for (final month in newest.skip(dailyMonths))
        if (kept[keyOf(month)] == null &&
            figures[keyOf(month)] == null &&
            !noTrade.contains(keyOf(month)))
          month.year,
    };
    for (final year in going && !_otc.contains(code) ? years : const <int>{}) {
      final result = await gateway.yearFigures(code, year);
      final value = result.value;
      if (value == null && result.state != MarketState.missing) {
        // The run stops here, as at a month that cannot be read (review
        // 52 #4, review 72 #2); noted, so a year report that keeps
        // failing is seen rather than quietly costing a request a month.
        ErrorLog.instance.record(
          ErrorSteps.priceHistory,
          // Exception to error data: a MarketState's name.
          StateError('A TWSE year report could not be read: ${result.state}'),
          StackTrace.current,
        );
        going = false;
        break;
      }
      for (final figure in value ?? const <MonthFigure>[]) {
        if (parseDecimal(figure.decimalPrice) case final price?) {
          figures[YearMonth(figure.year, figure.month).toString()] = price;
          changed = true;
        }
      }
      // The year's older months it gave no figure for had no trade, such
      // as those before the stock was listed: kept, so they are not asked
      // again next run. Only from a report read now (or found missing),
      // never from a stale copy standing in for one (review 74 #4).
      final current =
          result.state == MarketState.available ||
          result.state == MarketState.missing;
      for (var m = 1; current && m <= 12; m++) {
        final key = YearMonth(year, m).toString();
        if (older.contains(key) && figures[key] == null && noTrade.add(key)) {
          changed = true;
        }
      }
      onPartial?.call(line());
    }
    if (going) {
      for (final month in newest.skip(dailyMonths)) {
        // A month TWSE's year report found with no trade is still asked
        // once, as every month is: the month's fetch is what asks TPEx too,
        // so a stock that moved from 上櫃 to 上市 keeps its older closes
        // (review 108, R108-1). Once kept empty, both exchanges said so,
        // and it is not asked again (review 98, R98-5). A mark an earlier
        // build wrote without the month's fetch has no month kept, so it
        // is asked here and mended.
        final key = keyOf(month);
        if (noTrade.contains(key) && (kept[key]?.isEmpty ?? false)) continue;
        if (!await daily(month)) break;
      }
    }
    final closes = [for (final month in months) ...?read[keyOf(month)]];
    if (changed) await _write();
    if (await _source.keepPastCloses(
      code,
      closes,
      reshapedBy: _holdings.reshapedBy,
    )) {
      _publish();
    }
    return line();
  }

  Future<List<(DateTime, double)>?> _fetchMonth(
    MarketDataGateway gateway,
    String code,
    int year,
    int month,
  ) async {
    for (final otc in _otc.contains(code) ? [true, false] : [false, true]) {
      final result = await gateway.monthCloses(code, year, month, otc: otc);
      final value = result.value;
      if (value != null && value.isNotEmpty) {
        if (otc) _otc.add(code);
        return [
          for (final c in value)
            if (parseDecimal(c.decimalPrice) case final price?)
              (c.date.asUtcMidnight, price),
        ];
      }
      // Only an exchange's own "no such data" lets the other be asked; a
      // failure, or an old copy standing in for one, is no answer.
      if (result.state != MarketState.missing) return null;
    }
    // Both exchanges said they have no trade of it that month: an empty
    // month, kept.
    return const [];
  }

  /// The empty months kept that this run has asked again, by code and
  /// month.
  final _rechecked = <String>{};

  /// Keeps every code's finished months, sealed. A month whose days are
  /// kept draws them, never its figure: the figure goes (review 72 #5).
  Future<void> _write() async {
    for (final MapEntry(:key, :value) in _months.entries) {
      _figures[key]?.removeWhere((month, _) => value.containsKey(month));
    }
    await kept?.write({
      for (final MapEntry(:key, :value) in _months.entries)
        key: (
          otc: _otc.contains(key),
          months: value,
          figures: _figures[key] ?? const {},
          noTrade: _noTrade[key] ?? const {},
        ),
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _changes.removeListener(_changed);
    super.dispose();
  }
}
