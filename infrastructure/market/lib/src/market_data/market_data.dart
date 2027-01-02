import 'dart:async';
import 'dart:convert';

import 'package:core/foundation_values.dart';

import 'closes.dart';
import 'day_rates.dart';
import 'market_day.dart';
import 'rate_days.dart';
import 'rates_now.dart';

export 'closes.dart' show DayClose, MonthFigure, StockClose;
export 'day_rates.dart' show DayRates;
export 'market_day.dart';
export 'rate_days.dart' show RateDay;
export 'rates_now.dart' show RateNow;

/// Every value here is informational. What was actually traded or
/// converted is what the user books.
enum MarketState { available, stale, missing, unsupported, failed }

final class MarketResult<T> {
  const MarketResult(
    this.state, {
    this.value,
    this.reason,
    this.unreached = false,
  });

  final MarketState state;
  final T? value;

  /// Whether the exchange's list itself could not be had (no connection,
  /// a refused request), as against having no such figure.
  final bool unreached;

  /// Why the value is not [MarketState.available]; not for display.
  final String? reason;
}

final class MarketResponse {
  const MarketResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

abstract interface class MarketTransport {
  Future<MarketResponse> get(Uri uri);
}

/// Largest response body accepted, in UTF-8 bytes as it comes over the
/// network, unpacked: the transport stops reading past it. TPEx's daily
/// snapshot was 5.1 MiB at the end of 2026, nine rows in ten of warrants,
/// whose number comes and goes with the market: the cap leaves three times
/// that, as a list past it leaves every stock of TPEx's without a close.
/// The gateway checks the decoded text against the same
/// number in UTF-16 code units (`String.length`), which is never more than
/// its UTF-8 bytes: it refuses nothing the transport let through, and still
/// caps a transport that does not count bytes.
const marketResponseLimit = 16 * 1024 * 1024;

/// The exchanges whose closes are read: TWSE (listed) and TPEx (over the
/// counter).
enum Exchange { twse, tpex }

/// A stock or ETF as its exchange lists it: the code, on [Exchange.twse]
/// or [Exchange.tpex].
final class Listing {
  const Listing(this.symbol, {this.market = Exchange.twse});

  final String symbol;
  final Exchange market;
}

/// Daily closing prices (TWSE, TPEx), the day's exchange rates (the
/// central banks', gathered by Frankfurter; TAIFEX's when it cannot be
/// had) and those of the moment (RTER's): free sources, no account needed. A snapshot is fetched once and
/// shared by every holding; requests in flight are shared, and a failure
/// is not retried for [retryAfter], falling back to the last snapshot as
/// stale.
final class MarketDataGateway {
  MarketDataGateway({
    required this._transport,
    DateTime Function()? clock,
    this.cacheTtl = refreshGap,
    this.retryAfter = const Duration(minutes: 1),
    this.maximumObservationAge = const Duration(days: 4),
    this.monthReportGap = defaultMonthReportGap,
    this.requestDeadline = defaultRequestDeadline,
    this.listDeadline = defaultListDeadline,
    Future<void> Function(Duration gap)? pause,
    Future<Object?> Function(String body)? decodeJson,
  }) : _clock = clock ?? DateTime.now,
       _pause = pause ?? Future<void>.delayed,
       _decode = decodeJson ?? _decodeHere {
    if (cacheTtl <= Duration.zero ||
        retryAfter < Duration.zero ||
        maximumObservationAge < Duration.zero ||
        monthReportGap < Duration.zero ||
        requestDeadline <= Duration.zero ||
        listDeadline <= Duration.zero) {
      throw ArgumentError('Invalid market data time policy');
    }
  }

  /// How long a fetched snapshot stands before the exchanges are asked
  /// again: the gateway's [cacheTtl] and the app's market refresh gap,
  /// one number.
  static const refreshGap = Duration(minutes: 20);

  /// How long the rates of the moment stand: they move all day, and the
  /// source itself gathers them anew every few minutes.
  static const nowGap = Duration(minutes: 2);

  /// The least time between two month-report requests to one exchange:
  /// TWSE blocks an address that asks for more than a few
  /// every few seconds, and then refuses its other reports too.
  static const defaultMonthReportGap = Duration(seconds: 2);

  /// How long a month report's reply is waited for before the request
  /// counts as failed: one hung reply does not hold its
  /// host's month reports, which wait their turn behind it.
  static const defaultRequestDeadline = Duration(seconds: 30);

  /// How long a day list's or the day's rates' whole reply is waited for
  /// before the request counts as failed: a source that sends a little
  /// at a time does not hold the request open for minutes. TPEx's list is
  /// over 5 MiB, sent packed in under half a MiB, so this leaves room for
  /// about 4 KB/s.
  static const defaultListDeadline = Duration(minutes: 2);

  /// TWSE's answer to a month with no trade of the stock: the one
  /// non-OK `stat` that means an empty month; any other (a busy or error
  /// reply) is a failure.
  static const twseNoData = '很抱歉，沒有符合條件的資料!';

  static final twseUri = Uri.https(
    'openapi.twse.com.tw',
    '/v1/exchangeReport/STOCK_DAY_ALL',
  );
  static final tpexUri = Uri.https(
    'www.tpex.org.tw',
    '/openapi/v1/tpex_mainboard_daily_close_quotes',
  );

  /// The rates the central banks publish each day, as Frankfurter gathers
  /// them, in euros: every currency the app offers at once, whichever the
  /// book holds, so the request tells nothing of it. Through the euro and
  /// not from NT\$, whose own rates have too few digits to turn round.
  static final ratesUri = Uri.https('api.frankfurter.dev', '/v2/rates', {
    'base': _eur.code,
    'quotes': [
      for (final code in Currency.supported)
        if (code != _eur.code) code,
    ].join(','),
  });

  /// The rates of [codes] on each day since [from], as [ratesUri]: the
  /// weekends stand as the Friday before them.
  static Uri daysUri(Iterable<String> codes, BusinessDate from) =>
      Uri.https(ratesUri.host, ratesUri.path, {
        'base': _eur.code,
        'quotes': [
          Currency.ntd,
          for (final code in codes)
            if (code != _eur.code && code != Currency.ntd) code,
        ].join(','),
        'from': '$from',
      });

  static bool _isDays(Uri uri) =>
      uri.host == ratesUri.host && uri.queryParameters.containsKey('from');

  /// The rates of the moment (全球即時匯率), as RTER gathers them from banks
  /// and markets: every currency at once, the same request from everyone.
  /// Open to any program that names it (CC BY-SA 3.0 Taiwan).
  static final nowUri = Uri.https('tw.rter.info', '/capi.php');

  /// TAIFEX's rates of each day of the month (每日外幣參考匯率), read when
  /// [ratesUri] cannot be: from the exchange itself, but for fewer
  /// currencies.
  static final spareRatesUri = Uri.https(
    'openapi.taifex.com.tw',
    '/v1/DailyForeignExchangeRates',
  );

  /// TWSE's month report of one listed stock: each trading day's open,
  /// high, low and close. The fallback for a stock the daily snapshot
  /// has no close for, such as one not traded that day.
  static const twseHistoryHost = 'www.twse.com.tw';
  static Uri twseHistoryUri(String symbol, int year, int month) =>
      Uri.https(twseHistoryHost, '/exchangeReport/STOCK_DAY', {
        'response': 'json',
        'date': '$year${month.toString().padLeft(2, '0')}01',
        'stockNo': symbol,
      });

  /// TWSE's year of one listed stock month by month (個股月成交資訊,
  /// FMSRFK): each month's high, low and weighted average price, in one
  /// request for the whole year. It has no month's close.
  static Uri twseYearUri(String symbol, int year) => Uri.https(
    twseHistoryHost,
    '/rwd/zh/afterTrading/FMSRFK',
    {'date': '${year}0101', 'stockNo': symbol, 'response': 'json'},
  );

  /// TPEx's month report of one stock traded over the counter: each
  /// trading day's open, high, low and close, under `tables[0]`.
  static Uri tpexHistoryUri(String symbol, int year, int month) =>
      Uri.https('www.tpex.org.tw', '/www/zh-tw/afterTrading/tradingStock', {
        'code': symbol,
        'date': '$year/${month.toString().padLeft(2, '0')}/01',
        'response': 'json',
      });

  /// TWSE's quote board (基本市況報導), the one TWSE's own pages read:
  /// listed and over-the-counter alike, often with a day's close before
  /// the day lists have it. It has no published contract and may change
  /// at any time, so it is only asked for a close the day lists lack or
  /// hold only one of an earlier session of ([lastSession]), never first
  /// (the second of three layers: day lists, this board, a price typed by
  /// hand).
  static const misHost = 'mis.twse.com.tw';

  /// The quote board's reply for [symbols], at most [boardBatch] of them,
  /// each asked as listed and as traded over the counter at once: only
  /// the one it is traded on answers.
  static Uri misUri(Iterable<String> symbols) =>
      Uri.https(misHost, '/stock/api/getStockInfo.jsp', {
        'ex_ch': [for (final symbol in symbols) 'tse_$symbol.tw|otc_$symbol.tw']
            .join('|'),
        'json': '1',
        'delay': '0',
      });

  /// How many stocks one request to the quote board asks for: a few dozen
  /// held are a request or two, and its address stays short.
  static const boardBatch = 20;

  final MarketTransport _transport;
  final DateTime Function() _clock;

  /// Decodes an exchange's JSON snapshot, a few MiB: the app passes one
  /// that runs on another isolate so the screen does not stall.
  final Future<Object?> Function(String body) _decode;
  final Duration cacheTtl;
  final Duration retryAfter;
  final Duration maximumObservationAge;

  /// The least time between two requests to one host that name the stocks
  /// they ask for: a month report's, or the quote board's.
  final Duration monthReportGap;

  /// How long a reply on single stocks (a month or year report, the quote
  /// board) is waited for ([defaultRequestDeadline]).
  final Duration requestDeadline;

  /// How long any other reply is waited for ([defaultListDeadline]).
  final Duration listDeadline;
  final Future<void> Function(Duration gap) _pause;

  /// Each host's turn for its next request of single stocks ([_turn]):
  /// done once the one before it has its reply and [monthReportGap] has
  /// passed.
  final _turns = <String, Future<void>>{};
  final _cache = <Uri, _Snapshot>{};
  final _failedAt = <Uri, DateTime>{};
  final _pending = <Uri, Future<_Fetch>>{};

  /// Where [market]'s day list is, and what it calls a code, a close and
  /// a name.
  static (Uri, String, String, String) _listOf(Exchange market) =>
      switch (market) {
        Exchange.twse => (twseUri, 'Code', 'ClosingPrice', 'Name'),
        Exchange.tpex => (
          tpexUri,
          'SecuritiesCompanyCode',
          'Close',
          'CompanyName',
        ),
      };

  /// What each stock and ETF of the day lists is called, by code; a list
  /// that could not be had leaves its own out.
  Future<Map<String, String>> listedNames() async {
    final names = <String, String>{};
    for (final market in Exchange.values) {
      final (uri, codeKey, _, nameKey) = _listOf(market);
      try {
        final rows = (await _fetch(uri)).snapshot?.rows(codeKey) ?? const {};
        for (final MapEntry(key: code, value: row) in rows.entries) {
          if (!_symbol.hasMatch(code)) continue;
          if (row[nameKey] case final String name when name.trim() != '') {
            names.putIfAbsent(code, name.trim);
          }
        }
      } on FormatException {
        continue;
      }
    }
    return names;
  }

  /// The latest close of a TWSE or TPEx stock or ETF traded in NT$; one
  /// dated after today is refused as failed.
  Future<MarketResult<StockClose>> stockClose(Listing instrument) async {
    final (uri, codeKey, priceKey, nameKey) = _listOf(instrument.market);
    if (!_symbol.hasMatch(instrument.symbol)) {
      return const MarketResult(
        MarketState.unsupported,
        reason: 'Only TWSE and TPEx stocks and ETFs in NT\$',
      );
    }
    final fetched = await _fetch(uri);
    final snapshot = fetched.snapshot;
    if (snapshot == null) {
      return MarketResult(
        fetched.state,
        reason: fetched.reason,
        unreached: fetched.state == MarketState.failed,
      );
    }
    try {
      final row = snapshot.row(codeKey, instrument.symbol);
      if (row == null) {
        return const MarketResult(MarketState.missing, reason: 'Not listed');
      }
      final price = _positiveDecimal(row[priceKey]);
      if (price == null) {
        return const MarketResult(MarketState.missing, reason: 'No trade');
      }
      final asOf = rocDate(row['Date']);
      // A close dated after today is no close: never taken, so it
      // cannot move the day the holdings are quoted on.
      if (_ahead(asOf)) {
        return const MarketResult(MarketState.failed, reason: 'Future date');
      }
      final name = row[nameKey];
      final close = StockClose(
        symbol: instrument.symbol,
        decimalPrice: price,
        asOf: asOf,
        fetchedAt: snapshot.fetchedAt,
        name: name is String && name.trim().isNotEmpty ? name.trim() : null,
        decimalChange: _signedDecimal(row['Change']),
      );
      final stale = fetched.state == MarketState.stale || _old(asOf);
      return MarketResult(
        stale ? MarketState.stale : MarketState.available,
        value: close,
        reason: stale ? fetched.reason ?? 'Old observation' : null,
      );
    } on FormatException {
      return const MarketResult(MarketState.failed, reason: 'Bad snapshot');
    }
  }

  /// The last close of listed [symbol] in TWSE's month reports, this
  /// month's and, when it has none yet, last month's: the price before a
  /// day with no trade, or one the daily snapshot leaves out. Stale when
  /// older than [maximumObservationAge].
  Future<MarketResult<StockClose>> listedHistoryClose(String symbol) async {
    if (!_symbol.hasMatch(symbol)) {
      return const MarketResult(
        MarketState.unsupported,
        reason: 'Only TWSE stocks and ETFs',
      );
    }
    final today = marketDate(_clock());
    MarketResult<StockClose>? last;
    for (var back = 0; back < 2; back++) {
      final (year, month) = shiftMonth(today.year, today.month, -back);
      final uri = twseHistoryUri(symbol, year, month);
      final fetched = await _fetch(uri);
      final snapshot = fetched.snapshot;
      if (snapshot == null) {
        last = MarketResult(fetched.state, reason: fetched.reason);
        continue;
      }
      try {
        final close = _lastClose(snapshot, symbol);
        if (close == null) {
          last = const MarketResult(MarketState.missing, reason: 'No trade');
          continue;
        }
        final stale = fetched.state == MarketState.stale || _old(close.asOf);
        return MarketResult(
          stale ? MarketState.stale : MarketState.available,
          value: close,
          reason: stale ? fetched.reason ?? 'Old observation' : null,
        );
      } on FormatException {
        _forget(uri, snapshot);
        return const MarketResult(MarketState.failed, reason: 'Bad report');
      }
    }
    return last ?? const MarketResult(MarketState.missing, reason: 'No trade');
  }

  /// Each of [symbols]' close on TWSE's quote board ([misUri]): the last
  /// trade of a finished session, listed or over the counter. A price of a
  /// session still under way (before [marketClose] on the market's day) is
  /// no close and is not taken: missing. Stale when older than
  /// [maximumObservationAge]. Asked [boardBatch] at a time, one request
  /// after another as the month reports are; once one is refused the rest
  /// are not sent. [MarketResult.unreached] for each the board did not
  /// answer now, as against having no close of it.
  Future<Map<String, MarketResult<StockClose>>> boardCloses(
    Iterable<String> symbols,
  ) async {
    final results = <String, MarketResult<StockClose>>{};
    final asked = <String>[];
    for (final symbol in symbols.toSet()) {
      if (_symbol.hasMatch(symbol)) {
        asked.add(symbol);
      } else {
        results[symbol] = const MarketResult(
          MarketState.unsupported,
          reason: 'Only Taiwan stocks and ETFs',
        );
      }
    }
    _Fetch? refused;
    for (var from = 0; from < asked.length; from += boardBatch) {
      final batch = asked.skip(from).take(boardBatch).toList();
      final uri = misUri(batch);
      final fetched = refused ?? await _fetch(uri);
      for (final symbol in batch) {
        results[symbol] = _boardResult(uri, fetched, symbol);
      }
      if (fetched.state != MarketState.available) {
        refused = _Fetch(null, MarketState.failed, fetched.reason);
      }
    }
    return results;
  }

  /// What [fetched], the board's reply to [uri], says of [symbol].
  MarketResult<StockClose> _boardResult(
    Uri uri,
    _Fetch fetched,
    String symbol,
  ) {
    final snapshot = fetched.snapshot;
    final unreached = fetched.state != MarketState.available;
    if (snapshot == null) {
      return MarketResult(
        fetched.state,
        reason: fetched.reason,
        unreached: unreached,
      );
    }
    try {
      final close = _boardClose(snapshot, symbol);
      if (close == null) {
        return MarketResult(
          MarketState.missing,
          reason: 'No close',
          unreached: unreached,
        );
      }
      final stale = unreached || _old(close.asOf);
      return MarketResult(
        stale ? MarketState.stale : MarketState.available,
        value: close,
        reason: stale ? fetched.reason ?? 'Old observation' : null,
        unreached: unreached,
      );
    } on FormatException {
      _forget(uri, snapshot);
      return const MarketResult(
        MarketState.failed,
        reason: 'Bad quote',
        unreached: true,
      );
    }
  }

  /// The close of [symbol] in a quote board reply: its row's last trade
  /// (`z`), dated by `d` (yyyymmdd); the change from the close before
  /// (`y`). Null when the board has no row of it, no trade, or a session
  /// still under way.
  StockClose? _boardClose(_Snapshot snapshot, String symbol) {
    final body = snapshot.decoded;
    if (body is! Map<String, Object?>) {
      throw const FormatException('Expected a quote board');
    }
    final rows = body['msgArray'];
    if (rows is! List) throw const FormatException('Expected quote rows');
    final now = _clock();
    for (final row in rows) {
      if (row is! Map<String, Object?>) {
        throw const FormatException('Invalid quote row');
      }
      if (row['c'] != symbol) continue;
      final last = row['z'];
      final price = last is String ? _positiveDecimal(last) : null;
      if (price == null) continue;
      final asOf = _gregorianDate(row['d']);
      // A day after today is no close; today's before the market
      // closes is a price of the session, not its close.
      if (_ahead(asOf)) continue;
      if (asOf == marketDate(now) && now.isBefore(marketCloseOn(asOf))) {
        continue;
      }
      final before = row['y'];
      final previous = before is String ? _positiveDecimal(before) : null;
      final name = row['n'];
      return StockClose(
        symbol: symbol,
        decimalPrice: price,
        asOf: asOf,
        fetchedAt: snapshot.fetchedAt,
        name: name is String && name.trim().isNotEmpty ? name.trim() : null,
        decimalChange: previous == null
            ? null
            : _decimalDifference(price, previous),
      );
    }
    return null;
  }

  /// Lets go of [snapshot] of [uri], a month report not served (a busy or
  /// error reply): the next ask fetches it again rather than reading the
  /// refusal for [cacheTtl].
  void _forget(Uri uri, _Snapshot snapshot) {
    if (identical(_cache[uri], snapshot)) _cache.remove(uri);
  }

  /// Every trading day's close of [symbol] in [year]/[month], oldest
  /// first, none dated after today: from TWSE's month report, or TPEx's
  /// when [otc]. Missing when the exchange has no such stock or no trade
  /// that month.
  Future<MarketResult<List<DayClose>>> monthCloses(
    String symbol,
    int year,
    int month, {
    bool otc = false,
  }) async {
    if (!_symbol.hasMatch(symbol)) {
      return const MarketResult(
        MarketState.unsupported,
        reason: 'Only Taiwan stocks and ETFs',
      );
    }
    final uri = otc
        ? tpexHistoryUri(symbol, year, month)
        : twseHistoryUri(symbol, year, month);
    final fetched = await _fetch(uri);
    final snapshot = fetched.snapshot;
    if (snapshot == null) {
      return MarketResult(fetched.state, reason: fetched.reason);
    }
    try {
      final closes = [
        // A day after today is no trading day yet.
        for (final close in monthReportCloses(snapshot.decoded))
          if (!_ahead(close.date)) close,
      ];
      return MarketResult(
        closes.isEmpty ? MarketState.missing : MarketState.available,
        value: closes,
        reason: closes.isEmpty ? 'No trade' : null,
      );
    } on FormatException {
      _forget(uri, snapshot);
      return const MarketResult(MarketState.failed, reason: 'Bad report');
    }
  }

  /// Each finished month's figure of listed [symbol] in [year], oldest
  /// first, from TWSE's year report ([twseYearUri]): one request, paced
  /// like the month reports, for a year the chart would otherwise ask
  /// twelve times for. The month this is asked in, and any after
  /// it, are left out: not yet finished. Missing when TWSE has no such
  /// stock or no trade that year; a busy or error reply fails, or is stale
  /// when an earlier copy stands in.
  Future<MarketResult<List<MonthFigure>>> yearFigures(
    String symbol,
    int year,
  ) async {
    if (!_symbol.hasMatch(symbol)) {
      return const MarketResult(
        MarketState.unsupported,
        reason: 'Only Taiwan stocks and ETFs',
      );
    }
    final uri = twseYearUri(symbol, year);
    final fetched = await _fetch(uri);
    final snapshot = fetched.snapshot;
    if (snapshot == null) {
      return MarketResult(fetched.state, reason: fetched.reason);
    }
    try {
      final today = marketDate(_clock());
      final figures = [
        for (final figure in yearReportFigures(snapshot.decoded))
          if (monthIndex(figure.year, figure.month) <
              monthIndex(today.year, today.month))
            figure,
      ];
      // A copy kept from before, standing in for a request that failed,
      // is told as stale: its missing months may have traded since.
      final stale = fetched.state == MarketState.stale;
      return MarketResult(
        stale
            ? MarketState.stale
            : figures.isEmpty
            ? MarketState.missing
            : MarketState.available,
        value: figures,
        reason: stale ? fetched.reason : (figures.isEmpty ? 'No trade' : null),
      );
    } on FormatException {
      _forget(uri, snapshot);
      return const MarketResult(MarketState.failed, reason: 'Bad report');
    }
  }

  /// The newest day with a close in a month report; null when the month
  /// has none, or the report says there is no such data.
  StockClose? _lastClose(_Snapshot snapshot, String symbol) {
    final report = snapshot.decoded;
    if (report is! Map<String, Object?>) {
      throw const FormatException('Expected a report');
    }
    // Only TWSE's own "no data" is a month with none; a busy or error
    // reply is a failure.
    final stat = report['stat'];
    if (_saysNoData(stat)) return null;
    if (stat != 'OK') throw const FormatException('Report not served');
    final fields = report['fields'];
    final rows = report['data'];
    if (fields is! List || rows is! List) {
      throw const FormatException('Expected fields and rows');
    }
    final dayAt = fields.indexOf('日期');
    final closeAt = fields.indexOf('收盤價');
    final changeAt = fields.indexOf('漲跌價差');
    if (dayAt < 0 || closeAt < 0) {
      throw const FormatException('Unexpected report columns');
    }
    for (final row in rows.reversed) {
      if (row is! List || row.length != fields.length) {
        throw const FormatException('Invalid report row');
      }
      final price = _positiveDecimal(row[closeAt]);
      if (price == null) continue;
      final asOf = _rocSlashDate(row[dayAt]);
      // A day after today is no trading day yet.
      if (_ahead(asOf)) continue;
      return StockClose(
        symbol: symbol,
        decimalPrice: price,
        asOf: asOf,
        fetchedAt: snapshot.fetchedAt,
        decimalChange: changeAt < 0 ? null : _signedDecimal(row[changeAt]),
      );
    }
    return null;
  }

  /// The day's rates of every currency the sources have. TAIFEX's stand
  /// in when Frankfurter's cannot be had today, unless an older copy of
  /// those is no older than they are; [MarketResult.reason] then still
  /// says why, for a source had but not readable to be noted.
  Future<MarketResult<DayRates>> rates() async {
    final first = await _fetch(ratesUri);
    final kept = first.snapshot?.rates;
    if (first.state == MarketState.available) {
      return MarketResult(first.state, value: kept);
    }
    final spare = await _fetch(spareRatesUri);
    final other = spare.snapshot?.rates;
    if (other != null &&
        spare.state == MarketState.available &&
        (kept == null || other.asOf.compareTo(kept.asOf) > 0)) {
      return MarketResult(spare.state, value: other, reason: first.reason);
    }
    return MarketResult(first.state, value: kept, reason: first.reason);
  }

  /// What [codes] were worth on each day since [from], for 匯率: a run of
  /// them has no second source, so an older copy stands in, stale.
  Future<MarketResult<List<RateDay>>> rateDays(
    Iterable<String> codes,
    BusinessDate from,
  ) async {
    final fetched = await _fetch(daysUri(codes, from));
    return MarketResult(
      fetched.state,
      value: fetched.snapshot?.days,
      reason: fetched.reason,
    );
  }

  /// What each currency is worth at this moment, for 匯率: one that is not
  /// among them has no trade of these days.
  Future<MarketResult<Map<String, RateNow>>> ratesNow() async {
    final fetched = await _fetch(nowUri);
    return MarketResult(
      fetched.state,
      value: fetched.snapshot?.now,
      reason: fetched.reason,
    );
  }

  /// Whether [day] is after today in Taipei.
  bool _ahead(BusinessDate day) => day.compareTo(marketDate(_clock())) > 0;

  bool _old(BusinessDate asOf) {
    final today = marketDate(_clock());
    final age = _epochDay(today) - _epochDay(asOf);
    return age < 0 || age > maximumObservationAge.inDays;
  }

  Future<_Fetch> _fetch(Uri uri) {
    final now = _clock().toUtc();
    final cached = _cache[uri];
    if (cached != null &&
        !now.isBefore(cached.fetchedAt.value) &&
        now.difference(cached.fetchedAt.value) <
            (uri == nowUri ? nowGap : cacheTtl)) {
      return Future.value(_Fetch(cached, MarketState.available));
    }
    final inFlight = _pending[uri];
    if (inFlight != null) return inFlight;
    final failed = _failedAt[uri];
    if (failed != null && now.difference(failed) < retryAfter) {
      return Future.value(_fallback(cached, 'Retrying later'));
    }
    final future = _request(uri, cached, UtcInstant(now));
    _pending[uri] = future;
    return future.whenComplete(() => _pending.remove(uri));
  }

  /// Whether [uri] asks for a month report.
  static bool _isMonthReport(Uri uri) =>
      uri.host == twseHistoryHost || uri.path == tpexHistoryUri('', 1, 1).path;

  /// Whether [uri] names the stocks it asks for: a month report or the
  /// quote board. Small replies, each waiting its turn ([_turn]).
  static bool _ofStocks(Uri uri) => _isMonthReport(uri) || uri.host == misHost;

  /// Waits for [uri]'s turn when it is [_ofStocks]: one request to a
  /// host at a time, the next sent [monthReportGap] after the reply to
  /// the one before is in; any other goes at once. Returns
  /// what ends the turn, to call once the reply is in, or failed.
  Future<void Function()> _turn(Uri uri) async {
    if (!_ofStocks(uri)) return () {};
    final before = _turns[uri.host] ?? Future<void>.value();
    final replied = Completer<void>();
    _turns[uri.host] = replied.future.then((_) => _pause(monthReportGap));
    await before;
    return replied.complete;
  }

  Future<_Fetch> _request(Uri uri, _Snapshot? prior, UtcInstant now) async {
    // Why a page that came did not read, as the lookups name it.
    String? unread;
    try {
      final replied = await _turn(uri);
      final MarketResponse response;
      try {
        final asked = _transport.get(uri);
        // One stock's reply (a month report, the quote board) is small:
        // waited for less than a day list of the whole market.
        response = await asked.timeout(
          _ofStocks(uri) ? requestDeadline : listDeadline,
        );
      } finally {
        replied();
      }
      if (response.statusCode == 200 &&
          response.body.length <= marketResponseLimit) {
        final snapshot = _Snapshot(now);
        final ofRates =
            uri.host == ratesUri.host || uri == spareRatesUri || uri == nowUri;
        final today = marketDate(now.value);
        // A page that is not the source's, such as a maintenance page
        // sent with 200, fails like a bad status: the last good snapshot
        // stands in, stale, rather than being replaced by it, and the
        // source is asked again after [retryAfter].
        try {
          final decoded = await _decode(response.body);
          if (_isDays(uri)) {
            snapshot.days = readRateDays(decoded, today: today);
          } else if (uri == nowUri) {
            snapshot.now = readRatesNow(
              decoded,
              now: now,
              maximumAge: maximumObservationAge,
            );
          } else if (ofRates) {
            snapshot.rates = uri == ratesUri
                ? readRates(decoded, now, today: today)
                : readSpareRates(decoded, now, today: today);
          } else {
            snapshot.decoded = decoded;
          }
          _cache[uri] = snapshot;
          _failedAt.remove(uri);
          return _Fetch(snapshot, MarketState.available);
        } on FormatException {
          // Told by its reason below.
          unread = ofRates
              ? 'Bad board'
              : _isMonthReport(uri)
              ? 'Bad report'
              : 'Bad snapshot';
        } on FxException {
          // Told by its reason below.
          unread = 'Bad rate';
        }
      }
    } on Object {
      // A network failure is reported like a bad status below.
    }
    _failedAt[uri] = now.value;
    return _fallback(prior, unread ?? 'Request failed');
  }

  static _Fetch _fallback(_Snapshot? prior, String reason) => _Fetch(
    prior,
    prior == null ? MarketState.failed : MarketState.stale,
    reason,
  );
}

final class _Fetch {
  const _Fetch(this.snapshot, this.state, [this.reason]);

  final _Snapshot? snapshot;
  final MarketState state;
  final String? reason;
}

/// One fetched body, decoded at most once per use: rows by symbol for
/// the exchanges, the day's rates for the sources of those. Not the text
/// it came from, which can be several MiB.
final class _Snapshot {
  _Snapshot(this.fetchedAt);

  final UtcInstant fetchedAt;

  /// The exchange's rows as decoded JSON, until indexed; null when they
  /// did not decode.
  Object? decoded;
  Map<String, Map<String, Object?>>? _rows;
  DayRates? rates;
  List<RateDay>? days;
  Map<String, RateNow>? now;

  /// The row for [symbol]; a symbol listed twice makes the snapshot
  /// unusable for it.
  Map<String, Object?>? row(String key, String symbol) {
    final row = rows(key)[symbol];
    if (identical(row, _duplicate)) {
      throw const FormatException('Duplicate symbol');
    }
    return row;
  }

  /// Every row by its [key]. Throws a [FormatException] for no list.
  Map<String, Map<String, Object?>> rows(String key) => _rows ??= _index(key);

  Map<String, Map<String, Object?>> _index(String key) {
    final decoded = this.decoded;
    if (decoded is! List) throw const FormatException('Expected rows');
    final rows = <String, Map<String, Object?>>{};
    for (final row in decoded) {
      if (row is! Map<String, Object?>) {
        throw const FormatException('Invalid row');
      }
      final symbol = row[key];
      if (symbol is! String) continue;
      rows[symbol] = rows.containsKey(symbol) ? _duplicate : row;
    }
    // Indexed once: the list is no longer needed.
    this.decoded = null;
    return rows;
  }
}

const Map<String, Object?> _duplicate = {};

Future<Object?> _decodeHere(String body) async => jsonDecode(body);

final _eur = Currency.of('EUR');

/// Ordinary and preferred shares (2881A, 2887Z1); ETFs including bond,
/// leveraged and inverse ones (00679B, 00631L, 00632R); real estate trusts
/// (01001T), exchange-traded notes (020000, 02001L) and depositary receipts
/// (9103, 910322). The same as `isTaiwanSymbol` of `ledger_trade_costs`.
final _symbol = RegExp(
  r'^(?:[1-9][0-9]{3}(?:[A-Z]|Z[0-9])?|00[0-9]{2,4}[A-Z]?|01[0-9]{3}T|'
  r'02[0-9]{3}[0-9BLRS]|91[0-9]{4})$',
);

/// Whether a month report's [stat] is TWSE's "no data"
/// ([MarketDataGateway.twseNoData]), its punctuation aside.
bool _saysNoData(Object? stat) => stat is String && stat.contains(_noDataWords);

/// The words of [MarketDataGateway.twseNoData] without its punctuation.
const _noDataWords = '沒有符合條件的資料';

int _epochDay(BusinessDate date) {
  final instant = date.asUtcMidnight;
  return instant.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
}

/// A signed decimal as an exchange writes a change (`+5.0000`, `-1.50`,
/// ` 0.00`, `1,234.5`); null when it is not one.
String? _signedDecimal(Object? value) {
  if (value is! String) return null;
  final clean = value.replaceAll(',', '').replaceAll(' ', '');
  final match = RegExp(r'^([+-]?)([0-9]+(?:\.[0-9]+)?)$').firstMatch(clean);
  if (match == null) return null;
  return '${match[1] == '-' ? '-' : ''}${match[2]}';
}

/// A ROC date as a month report writes it, `115/10/01`.
BusinessDate _rocSlashDate(Object? value) {
  final match = value is String
      ? RegExp(r'^([0-9]{2,3})/([0-9]{2})/([0-9]{2})$').firstMatch(value.trim())
      : null;
  if (match == null) throw const FormatException('Invalid ROC date');
  return BusinessDate(
    int.parse(match[1]!) + rocYearOffset,
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
}

/// A date as the quote board writes it, `20261218`.
BusinessDate _gregorianDate(Object? value) {
  if (value is! String || !RegExp(r'^[0-9]{8}$').hasMatch(value)) {
    throw const FormatException('Invalid date');
  }
  final (year, month, day) = (
    int.parse(value.substring(0, 4)),
    int.parse(value.substring(4, 6)),
    int.parse(value.substring(6, 8)),
  );
  final date = DateTime.utc(year, month, day);
  if (date.month != month || date.day != day) {
    throw const FormatException('Invalid date');
  }
  return BusinessDate(year, month, day);
}

/// [a] − [b], both plain decimal text (`1085.0000`, `1070`), exactly:
/// signed, with the longer of their two scales, such as `15.0000`.
String _decimalDifference(String a, String b) {
  int scaleOf(String s) => s.contains('.') ? s.length - s.indexOf('.') - 1 : 0;
  final scale = scaleOf(a) > scaleOf(b) ? scaleOf(a) : scaleOf(b);
  BigInt units(String s) {
    final digits = s.replaceAll('.', '');
    return BigInt.parse(digits) * BigInt.from(10).pow(scale - scaleOf(s));
  }

  final difference = units(a) - units(b);
  final text = difference.abs().toString().padLeft(scale + 1, '0');
  final whole = text.substring(0, text.length - scale);
  final fraction = scale == 0 ? '' : '.${text.substring(text.length - scale)}';
  return '${difference.isNegative ? '-' : ''}$whole$fraction';
}

/// Decimal text with optional thousands separators; null for "no value"
/// markers and zero.
String? _positiveDecimal(Object? value) {
  if (value is! String) throw const FormatException('Expected decimal text');
  final text = value.trim();
  if (text.isEmpty || text == '--' || text == 'X' || text == '-') return null;
  if (text.length > 64 || !_decimal.hasMatch(text)) {
    throw const FormatException('Invalid decimal');
  }
  final clean = text.replaceAll(',', '');
  if (BigInt.parse(clean.replaceAll('.', '')) == BigInt.zero) return null;
  return clean;
}

final _decimal = RegExp(
  r'^(?:[0-9]+|[1-9][0-9]{0,2}(?:,[0-9]{3})+)(?:\.[0-9]{1,12})?$',
);

/// The closes in a month report of either exchange, oldest first: TWSE's
/// `fields` and `data` with `stat` OK, or TPEx's under `tables[0]` with
/// `stat` ok. Column names are matched without their spaces (TPEx writes
/// `日 期`). None for TWSE's "no data" ([MarketDataGateway.twseNoData])
/// or TPEx's ok with no table; any other `stat`, such as TWSE's busy
/// reply, throws a [FormatException]: a month not read, never an empty
/// one.
List<DayClose> monthReportCloses(Object? report) {
  if (report is! Map<String, Object?>) {
    throw const FormatException('Expected a report');
  }
  final stat = report['stat'];
  if (_saysNoData(stat)) return const [];
  if (stat is! String || stat.toUpperCase() != 'OK') {
    throw const FormatException('Report not served');
  }
  Object? fields = report['fields'];
  Object? rows = report['data'];
  final tables = report['tables'];
  if (tables is List && tables.isEmpty && fields == null) return const [];
  if (tables is List && tables.isNotEmpty && tables.first is Map) {
    final table = tables.first as Map;
    fields = table['fields'];
    rows = table['data'];
  }
  if (fields is! List || rows is! List) {
    throw const FormatException('Expected fields and rows');
  }
  final names = [for (final f in fields) '$f'.replaceAll(' ', '')];
  final dayAt = names.indexOf('日期');
  var closeAt = names.indexOf('收盤價');
  if (closeAt < 0) closeAt = names.indexOf('收盤');
  if (dayAt < 0 || closeAt < 0) {
    throw const FormatException('Unexpected report columns');
  }
  final closes = <DayClose>[];
  for (final row in rows) {
    if (row is! List || row.length <= (dayAt > closeAt ? dayAt : closeAt)) {
      throw const FormatException('Invalid report row');
    }
    final price = _positiveDecimal(row[closeAt]);
    if (price == null) continue;
    closes.add(DayClose(_rocSlashDate(row[dayAt]), price));
  }
  return closes;
}

/// The months in TWSE's year report (個股月成交資訊), oldest first: `年度`
/// (ROC), `月份` and `加權(A/B)平均價` under `fields` and `data` with
/// `stat` OK. None for TWSE's "no data"; any other `stat`, such as its
/// busy reply, throws a [FormatException]: a year not read, never an
/// empty one.
List<MonthFigure> yearReportFigures(Object? report) {
  if (report is! Map<String, Object?>) {
    throw const FormatException('Expected a report');
  }
  final stat = report['stat'];
  if (_saysNoData(stat)) return const [];
  if (stat is! String || stat.toUpperCase() != 'OK') {
    throw const FormatException('Report not served');
  }
  final fields = report['fields'];
  final rows = report['data'];
  if (fields is! List || rows is! List) {
    throw const FormatException('Expected fields and rows');
  }
  final names = [for (final f in fields) '$f'.replaceAll(' ', '')];
  final yearAt = names.indexOf('年度');
  final monthAt = names.indexOf('月份');
  final priceAt = names.indexWhere((n) => n.startsWith('加權'));
  if (yearAt < 0 || monthAt < 0 || priceAt < 0) {
    throw const FormatException('Unexpected report columns');
  }
  int whole(Object? value) {
    final n = value is int ? value : int.tryParse('$value'.trim());
    if (n == null) throw const FormatException('Expected a whole number');
    return n;
  }

  final figures = <MonthFigure>[];
  for (final row in rows) {
    if (row is! List || row.length != fields.length) {
      throw const FormatException('Invalid report row');
    }
    final month = whole(row[monthAt]);
    if (month < 1 || month > 12) throw const FormatException('Invalid month');
    final price = _positiveDecimal(row[priceAt]);
    if (price == null) continue;
    figures.add(MonthFigure(whole(row[yearAt]) + rocYearOffset, month, price));
  }
  figures.sort(
    (a, b) => monthIndex(a.year, a.month) - monthIndex(b.year, b.month),
  );
  return figures;
}
