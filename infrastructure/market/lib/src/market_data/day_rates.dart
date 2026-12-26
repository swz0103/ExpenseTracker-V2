import 'package:core/foundation_values.dart';

/// A day's rates, in NT$ for one unit of each currency: the middle of
/// what a bank pays for it and asks for it, so a figure to value by, not
/// one to change money at.
final class DayRates {
  DayRates({
    required this.asOf,
    required this.fetchedAt,
    required Map<String, FxRate> rates,
  }) : rates = Map.unmodifiable(rates);

  /// The day the rates are of, as the source writes it; never after the
  /// day they were fetched on in Taipei (D95).
  final BusinessDate asOf;
  final UtcInstant fetchedAt;
  final Map<String, FxRate> rates;

  FxRate? operator [](Currency currency) => rates[currency.code];
}

final _twd = Currency.of(Currency.ntd);
final _usd = Currency.of('USD');
final _eur = Currency.of('EUR');

/// Frankfurter's reply (`MarketDataGateway.ratesUri`): a row for each
/// currency, how much of it one euro is. Each is turned into NT\$ through
/// the euro's own rate. Dated [today], Taipei's, at the latest. Throws a
/// [FormatException] for anything else.
DayRates readRates(
  Object? decoded,
  UtcInstant fetchedAt, {
  required BusinessDate today,
}) {
  final perEuro = <String, FxRate>{};
  String? day;
  for (final row in rateRows(decoded)) {
    final quote = row['quote'];
    final rate = row['rate'];
    if (row['base'] != _eur.code || quote is! String) {
      throw const FormatException('Unexpected rate row');
    }
    // A currency this app does not offer is skipped.
    if (!Currency.supported.contains(quote)) continue;
    if (perEuro.containsKey(quote)) {
      throw const FormatException('Duplicate currency');
    }
    if (rate is! num || !rate.isFinite || rate <= 0) continue;
    perEuro[quote] = FxRate.parse(_eur, Currency.of(quote), '$rate');
    if (quote == _twd.code && row['date'] is String) {
      day = row['date']! as String;
    }
  }
  final euro = perEuro.remove(_twd.code);
  if (euro == null || day == null) {
    throw const FormatException('No rate of the euro in NT dollars');
  }
  return DayRates(
    asOf: _dayOf(day, today),
    fetchedAt: fetchedAt,
    rates: {
      _eur.code: euro,
      for (final MapEntry(key: code, value: rate) in perEuro.entries)
        code: _rounded(rate.inverse().then(euro)),
    },
  );
}

/// TAIFEX's reply (`MarketDataGateway.spareRatesUri`): a row for each day
/// of the month, the last taken. The US dollar and the renminbi in NT\$,
/// the others against the dollar. Throws a [FormatException] for anything
/// else.
DayRates readSpareRates(
  Object? decoded,
  UtcInstant fetchedAt, {
  required BusinessDate today,
}) {
  Map<String, Object?>? last;
  for (final row in rateRows(decoded)) {
    final day = row['Date'];
    if (day is! String) throw const FormatException('A row without a day');
    if (last == null || day.compareTo(last['Date']! as String) > 0) last = row;
  }
  if (last == null) throw const FormatException('No day');
  final row = last;
  FxRate? read(String key, Currency base, Currency quote) => switch (row[key]) {
    final String text when (double.tryParse(text) ?? 0) > 0 => FxRate.parse(
      base,
      quote,
      text,
    ),
    _ => null,
  };
  final dollar = read('USD/NTD', _usd, _twd);
  if (dollar == null) {
    throw const FormatException('No rate of the dollar in NT dollars');
  }
  FxRate? times(String code) =>
      read('$code/USD', Currency.of(code), _usd)?.then(dollar);
  FxRate? per(String code) =>
      read('USD/$code', _usd, Currency.of(code))?.inverse().then(dollar);
  final found = {
    _usd.code: dollar,
    'CNY': read('RMB/NTD', Currency.of('CNY'), _twd),
    for (final code in const ['EUR', 'GBP', 'AUD', 'NZD']) code: times(code),
    for (final code in const ['JPY', 'HKD']) code: per(code),
  };
  return DayRates(
    asOf: _dayOf(row['Date']! as String, today),
    fetchedAt: fetchedAt,
    rates: {
      for (final MapEntry(key: code, value: rate) in found.entries)
        if (rate != null) code: _rounded(rate),
    },
  );
}

/// The rows of a reply; throws when it is not a list of them, or empty.
Iterable<Map<String, Object?>> rateRows(Object? decoded) {
  if (decoded is! List || decoded.isEmpty) {
    throw const FormatException('Expected rows');
  }
  return decoded.map(
    (row) => row is Map<String, Object?>
        ? row
        : throw const FormatException('Invalid row'),
  );
}

/// [text] as a day, `2026-12-25` or `20261225`; [today], Taipei's, when it
/// is after that (D95: no figure is dated ahead).
BusinessDate _dayOf(String text, BusinessDate today) {
  final match = RegExp(r'^(\d{4})-?(\d{2})-?(\d{2})$').firstMatch(text);
  if (match == null) throw const FormatException('Not a day');
  final said = BusinessDate.parse('${match[1]}-${match[2]}-${match[3]}');
  return said.compareTo(today) > 0 ? today : said;
}

FxRate _rounded(FxRate rate) =>
    FxRate.parse(rate.base, rate.quote, _written(_worth(rate)));

double _worth(FxRate rate) => rate.numerator / rate.denominator;

/// [worth] at six digits, one more than the sources write: worked out from
/// two of theirs, the rest of its digits say nothing.
String _written(double worth) => worth.toStringAsPrecision(6);

/// [worth] as [_written], as a number.
double sixDigits(double worth) => double.parse(_written(worth));
