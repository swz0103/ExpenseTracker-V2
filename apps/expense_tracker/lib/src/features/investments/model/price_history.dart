import 'package:core/foundation_values.dart' show YearMonth;
import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:core/time/utc_days.dart';
import 'package:domain/investments.dart' show PriceLine;
import 'package:market/market_data.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import 'price_months.dart';

// A stock's closes back to a day, for its chart: `MarketFeed.history`.

/// What is known of the past months of the stocks a chart was opened for:
/// read from [PriceMonths] once, and added to by each [PriceHistoryRun].
final class KnownMonths {
  KnownMonths(this._store);

  /// Where finished months are kept, sealed; none in tests.
  final PriceMonths? _store;

  /// Each code's months of closes, by `yyyy-mm`: those kept and those
  /// read this run of the app.
  final _months = <String, Map<String, List<(DateTime, double)>>>{};

  /// Each code's month figures from TWSE's year report, by `yyyy-mm`:
  /// drawn where a month's days are not yet read, never a close.
  final _figures = <String, Map<String, double>>{};

  /// Each code's months, by `yyyy-mm`, its year report answered with no
  /// trade: that report is not asked for them again.
  final _noTrade = <String, Set<String>>{};

  /// Codes found on TPEx rather than TWSE.
  final _otc = <String>{};

  /// The empty months kept that this run of the app has asked again, by
  /// code and month.
  final _rechecked = <String>{};

  Future<void>? _loaded;

  /// Reads what was kept, once.
  Future<void> load() => _loaded ??= _load();

  Future<void> _load() async {
    final codes = await _store?.read() ?? const <String, CodeMonths>{};
    for (final MapEntry(:key, :value) in codes.entries) {
      _months.putIfAbsent(key, () => {...value.months});
      _figures.putIfAbsent(key, () => {...value.figures});
      _noTrade.putIfAbsent(key, () => {...value.noTrade});
      if (value.otc) _otc.add(key);
    }
  }

  /// Keeps every code's finished months, sealed. A month whose days are
  /// kept draws them, never its figure: the figure goes.
  Future<void> write() async {
    for (final MapEntry(:key, :value) in _months.entries) {
      _figures[key]?.removeWhere((month, _) => value.containsKey(month));
    }
    await _store?.write({
      for (final MapEntry(:key, :value) in _months.entries)
        key: (
          otc: _otc.contains(key),
          months: value,
          figures: _figures[key] ?? const {},
          noTrade: _noTrade[key] ?? const {},
        ),
    });
  }
}

/// One reading of [code]'s closes from a day to today, a request at a
/// time, newest first: the last [dailyMonths] months day by day, then
/// each older year not yet seen as one figure a month, then the older
/// months day by day. It stops at the first that cannot be read.
final class PriceHistoryRun {
  PriceHistoryRun(
    this._gateway,
    this._known,
    this.code, {
    required DateTime from,
    required DateTime today,
    this.onPartial,
  }) : _last = monthStart(today),
       _months = _known._months[code] ??= {},
       _figures = _known._figures[code] ??= {},
       _noTrade = _known._noTrade[code] ??= {} {
    _oldestFirst = monthStarts(from, _last).toList();
  }

  /// The newest months a chart reads day by day before any older one;
  /// the older months are drawn first from TWSE's year report, one
  /// request a year, as one figure a month.
  static const dailyMonths = 3;

  final MarketDataGateway _gateway;
  final KnownMonths _known;
  final String code;

  /// Told the line so far, first with what was kept and then as each
  /// answer comes.
  final void Function(PriceLine closes)? onPartial;

  /// The month under way, which is never kept.
  final DateTime _last;
  final Map<String, List<(DateTime, double)>> _months;
  final Map<String, double> _figures;
  final Set<String> _noTrade;
  late final List<DateTime> _oldestFirst;

  /// This run's months of days, this month's among them.
  final _read = <String, List<(DateTime, double)>>{};

  /// Whether anything was learnt that [KnownMonths.write] should keep.
  bool get changed => _changed;
  var _changed = false;

  static String _keyOf(DateTime month) => YearMonth.of(month).toString();

  /// The closes read day by day, oldest first.
  List<(DateTime, double)> get closes => [
    for (final month in _oldestFirst) ...?_read[_keyOf(month)],
  ];

  /// What is known by now, as the chart draws it.
  PriceLine get line {
    final points = <(DateTime, double)>[];
    final averages = <DateTime>{};
    for (final month in _oldestFirst) {
      final key = _keyOf(month);
      final days = _read[key] ?? (month == _last ? null : _months[key]);
      if (days != null) {
        points.addAll(days);
      } else if (_figures[key] case final figure?) {
        points.add((month, figure));
        averages.add(month);
      }
    }
    return PriceLine(points, averages: averages);
  }

  /// Reads what is not known, until it is or something cannot be read.
  Future<void> read() async {
    onPartial?.call(line);
    final newest = _oldestFirst.reversed;
    for (final month in newest.take(dailyMonths)) {
      if (!await _daily(month)) return;
    }
    final older = newest.skip(dailyMonths).toList();
    if (!await _yearsOf(older)) return;
    for (final month in older) {
      // A month TWSE's year report found with no trade is still asked
      // once, as every month is: the month's fetch is what asks TPEx too,
      // so a stock that moved from 上櫃 to 上市 keeps its older closes.
      // Once kept empty, both exchanges said so, and it is not asked
      // again. A mark an earlier build wrote without the month's fetch
      // has no month kept, so it is asked here and mended.
      final key = _keyOf(month);
      if (_noTrade.contains(key) && (_months[key]?.isEmpty ?? false)) continue;
      if (!await _daily(month)) return;
    }
  }

  /// The days of [key] kept, to be used as they are: an empty month kept
  /// is asked again once a run of the app, as an older version kept a
  /// busy reply as one; not one the year report found with no trade. Kept
  /// empty, both exchanges were asked ([_fetch]), so the mark is then
  /// trusted.
  List<(DateTime, double)>? _trusted(String key) {
    final days = _months[key];
    final doubted =
        days != null &&
        days.isEmpty &&
        !_noTrade.contains(key) &&
        _known._rechecked.add('$code $key');
    return doubted ? null : days;
  }

  /// Reads [month] day by day, kept or fetched; false when it could not
  /// be read.
  Future<bool> _daily(DateTime month) async {
    final key = _keyOf(month);
    final current = month == _last;
    if (!current) {
      if (_trusted(key) case final days?) {
        _read[key] = days;
        return true;
      }
    }
    final days = await _fetch(month);
    if (days == null) return false;
    if (!current) {
      _months[key] = days;
      _changed = true;
    }
    // Days found: the month had trade after all, on the exchange the
    // year report does not cover (TPEx), so its mark goes.
    if (days.isNotEmpty && _noTrade.remove(key)) _changed = true;
    _read[key] = days;
    onPartial?.call(line);
    return true;
  }

  /// Reads the year reports of [older], a request each, where a month has
  /// neither its days nor its figure, nor was found with no trade; TWSE's
  /// alone has a year report. False when one could not be read.
  Future<bool> _yearsOf(List<DateTime> older) async {
    if (_known._otc.contains(code)) return true;
    final keys = older.map(_keyOf).toSet();
    final years = <int>{
      for (final month in older)
        if (_unknown(_keyOf(month))) month.year,
    };
    for (final year in years) {
      if (!await _year(year, keys)) return false;
    }
    return true;
  }

  bool _unknown(String key) =>
      _months[key] == null && _figures[key] == null && !_noTrade.contains(key);

  /// Reads the report of [year], for its months among [wanted]; false when
  /// it could not be read.
  Future<bool> _year(int year, Set<String> wanted) async {
    final result = await _gateway.yearFigures(code, year);
    final value = result.value;
    final missing = result.state == MarketState.missing;
    if (value == null && !missing) {
      // The run stops here, as at a month that cannot be read; noted, so
      // a year report that keeps failing is seen rather than quietly
      // costing a request a month.
      ErrorLog.instance.record(
        ErrorSteps.priceHistory,
        // Exception to error data: a MarketState's name.
        StateError('A TWSE year report could not be read: ${result.state}'),
        StackTrace.current,
      );
      return false;
    }
    for (final figure in value ?? const <MonthFigure>[]) {
      if (parseDecimal(figure.decimalPrice) case final price?) {
        _figures[YearMonth(figure.year, figure.month).toString()] = price;
        _changed = true;
      }
    }
    // The year's older months it gave no figure for had no trade, such
    // as those before the stock was listed: kept, so they are not asked
    // again next run. Only from a report read now (or found missing),
    // never from a stale copy standing in for one.
    if (missing || result.state == MarketState.available) {
      for (var m = 1; m <= 12; m++) {
        final key = YearMonth(year, m).toString();
        if (!wanted.contains(key) || _figures[key] != null) continue;
        if (_noTrade.add(key)) _changed = true;
      }
    }
    onPartial?.call(line);
    return true;
  }

  /// The days of [month] from the exchange [code] is on; null when they
  /// could not be read.
  Future<List<(DateTime, double)>?> _fetch(DateTime month) async {
    final onOtc = _known._otc.contains(code);
    for (final otc in [onOtc, !onOtc]) {
      final result = await _gateway.monthCloses(
        code,
        month.year,
        month.month,
        otc: otc,
      );
      final value = result.value;
      if (value != null && value.isNotEmpty) {
        if (otc) _known._otc.add(code);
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
}
