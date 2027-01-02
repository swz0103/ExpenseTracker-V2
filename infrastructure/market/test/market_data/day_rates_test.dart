import 'dart:convert';

import 'package:core/foundation_values.dart';
import 'package:market/market_data.dart';
import 'package:market/src/market_data/day_rates.dart';
import 'package:test/test.dart';

/// Rows as Frankfurter writes them: what one euro is in each currency.
String page(Map<String, Object?> perEuro, {String day = '2026-12-25'}) =>
    jsonEncode([
      for (final MapEntry(:key, :value) in perEuro.entries)
        {'date': day, 'base': 'EUR', 'quote': key, 'rate': value},
    ]);

/// TAIFEX's rows, the later day not last.
const spare = '''[
  {"Date":"20261224","USD/NTD":"33.043","RMB/NTD":"4.942935","EUR/USD":"1.06805","USD/JPY":"161.955","GBP/USD":"1.27655","AUD/USD":"0.6514","USD/HKD":"7.8372","USD/RMB":"6.6849","USD/ZAR":"17.75095","NZD/USD":"0.5384"},
  {"Date":"20261223","USD/NTD":"33.096","RMB/NTD":"4.932429","EUR/USD":"1.0678","USD/JPY":"161.75","GBP/USD":"1.27595","AUD/USD":"0.6488","USD/HKD":"7.8375","USD/RMB":"6.7099","USD/ZAR":"17.8231","NZD/USD":"0.53645"}
]''';

/// Answers each source with its own page; null for one that is down.
final class _Sources implements MarketTransport {
  _Sources({this.first, this.second});

  String? first;
  String? second;
  final asked = <Uri>[];

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked.add(uri);
    final body = uri == MarketDataGateway.ratesUri ? first : second;
    return body == null
        ? const MarketResponse(503, '')
        : MarketResponse(200, body);
  }
}

void main() {
  // 12:00 on 26 December in Taipei.
  final fetched = UtcInstant(DateTime.utc(2026, 12, 26, 4));
  final today = BusinessDate(2026, 12, 26);

  double worth(DayRates rates, String code) {
    final rate = rates.rates[code]!;
    return rate.numerator / rate.denominator;
  }

  DayRates read(String body) =>
      readRates(jsonDecode(body), fetched, today: today);
  DayRates readSpare(String body) =>
      readSpareRates(jsonDecode(body), fetched, today: today);

  test('each currency is turned into NT\$ through the euro', () {
    final rates = read(
      page({
        'TWD': 35.348,
        'USD': 1.0689,
        'JPY': 173.11,
        'KRW': 1429.02,
        // Not offered by the app.
        'ZAR': 19.05,
      }),
    );
    expect(rates.asOf, BusinessDate(2026, 12, 25));
    expect(rates.fetchedAt, fetched);
    expect(rates.rates.keys, {'EUR', 'USD', 'JPY', 'KRW'});
    expect(worth(rates, 'EUR'), 35.348);
    // 35.348 / 1.0689 = 33.06951..., 35.348 / 173.11 = 0.2041938...,
    // 35.348 / 1429.02 = 0.02473583...: six digits of each.
    expect(worth(rates, 'USD'), 33.0695);
    expect(worth(rates, 'JPY'), 0.204194);
    expect(worth(rates, 'KRW'), 0.0247358);
    // US\$100 is NT\$3,307, rounded half up.
    expect(
      rates[Currency.of('USD')]!
          .convert(Money(Currency.of('USD'), BigInt.from(10000)))
          .minorUnits,
      BigInt.from(3307),
    );
  });

  test('a rate that is no rate leaves its currency out', () {
    final rates = read(page({'TWD': 35, 'USD': 0, 'JPY': null, 'HKD': 8.4}));
    expect(rates.rates.keys, {'EUR', 'HKD'});
  });

  test('a page that is not the day\'s rates is refused', () {
    for (final body in [
      '{}',
      '[]',
      '[1]',
      // Nothing to turn the others into NT\$ by.
      page({'USD': 1.0689}),
      page({'TWD': 0, 'USD': 1.0689}),
      page({'TWD': 35, 'USD': 1.0689}, day: 'today'),
      page({'TWD': 35, 'USD': 1.0689}, day: '2026-13-01'),
      '[{"date":"2026-12-25","base":"USD","quote":"TWD","rate":33.0}]',
      '[{"date":"2026-12-25","base":"EUR","quote":"TWD","rate":35.0},'
          '{"date":"2026-12-25","base":"EUR","quote":"TWD","rate":36.0}]',
      '[{"date":"2026-12-25","base":"EUR","rate":35.0}]',
    ]) {
      expect(() => read(body), throwsFormatException, reason: body);
    }
  });

  test('the spare source\'s last day is read, crossed through the '
      'dollar', () {
    final rates = readSpare(spare);
    expect(rates.asOf, BusinessDate(2026, 12, 24));
    expect(rates.rates.keys, {
      'USD', 'CNY', 'EUR', 'GBP', 'AUD', 'NZD', 'JPY', 'HKD', //
    });
    expect(worth(rates, 'USD'), 33.043);
    // Six digits of 4.942935, half up.
    expect(worth(rates, 'CNY'), closeTo(4.94294, 0.00001));
    // 1.06805 x 33.043 = 35.29157..., 33.043 / 161.955 = 0.2040257...
    expect(worth(rates, 'EUR'), 35.2916);
    expect(worth(rates, 'JPY'), 0.204026);
    for (final body in ['[]', '[{}]', '[{"Date":"20261224"}]']) {
      expect(() => readSpare(body), throwsFormatException, reason: body);
    }
  });

  test('no rates are dated after the day they are fetched on', () {
    expect(read(page({'TWD': 35}, day: '2026-12-27')).asOf, today);
    expect(readSpare(spare.replaceAll('20261224', '20270102')).asOf, today);
  });

  group('the gateway', () {
    late DateTime now;
    setUp(() => now = fetched.value);
    MarketDataGateway gateway(_Sources sources) =>
        MarketDataGateway(transport: sources, clock: () => now);

    test('asks for every currency at once, whichever is held', () {
      final asked = MarketDataGateway.ratesUri.queryParameters;
      expect(asked['base'], 'EUR');
      expect({
        ...asked['quotes']!.split(','),
        'EUR',
      }, Currency.supported.toSet());
    });

    test('asks the spare source only when the first fails', () async {
      final sources = _Sources(
        first: page({'TWD': 35.348, 'USD': 1.0689}),
        second: spare,
      );
      final result = await gateway(sources).rates();
      expect(result.state, MarketState.available);
      expect(result.value!.asOf, BusinessDate(2026, 12, 25));
      expect(sources.asked, [MarketDataGateway.ratesUri]);

      final down = _Sources(second: spare);
      final stood = await gateway(down).rates();
      expect(stood.state, MarketState.available);
      expect(stood.value!.asOf, BusinessDate(2026, 12, 24));
      expect(down.asked, [
        MarketDataGateway.ratesUri,
        MarketDataGateway.spareRatesUri,
      ]);
    });

    test('an unread page of the first source is told of though the spare '
        'stands in', () async {
      final result = await gateway(
        _Sources(first: '<html>maintenance</html>', second: spare),
      ).rates();
      expect(result.state, MarketState.available);
      expect(result.reason, 'Bad board');
    });

    test('an older copy stays while the spare source\'s is no newer', () async {
      final sources = _Sources(
        first: page({'TWD': 35.348, 'USD': 1.0689}),
        second: spare,
      );
      final market = gateway(sources);
      await market.rates();
      sources.first = null;
      now = now.add(const Duration(minutes: 21));
      // Of the 25th; the spare's of the 24th.
      final kept = await market.rates();
      expect(kept.state, MarketState.stale);
      expect(kept.value!.asOf, BusinessDate(2026, 12, 25));
      // Nor does the spare's of the same day.
      sources.second = spare.replaceAll('20261224', '20261225');
      now = now.add(const Duration(minutes: 21));
      final same = await market.rates();
      expect(same.state, MarketState.stale);
      expect(same.value!.rates, kept.value!.rates);
      // Two days on the spare has a newer day.
      now = now.add(const Duration(days: 2));
      sources.second = spare.replaceAll('20261224', '20261228');
      expect((await market.rates()).value!.asOf, BusinessDate(2026, 12, 28));
    });

    test('fails when neither can be had', () async {
      final result = await gateway(_Sources()).rates();
      expect(result.state, MarketState.failed);
      expect(result.value, isNull);
      expect(result.reason, 'Request failed');
    });
  });
}
