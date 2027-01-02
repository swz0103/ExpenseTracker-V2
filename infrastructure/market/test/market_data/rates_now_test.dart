import 'dart:convert';

import 'package:core/foundation_values.dart';
import 'package:market/market_data.dart';
import 'package:market/src/market_data/rates_now.dart';
import 'package:test/test.dart';

/// A reply as RTER writes it: by pair, what one US dollar is and when.
Map<String, Object?> pairs([Map<String, Object?> other = const {}]) => {
  'USDTWD': {'Exrate': 33.114, 'UTC': '2026-12-31 23:18:56'},
  'USDJPY': {'Exrate': 162.55, 'UTC': '2027-01-01 06:06:31'},
  'USDPLN': {'Exrate': 4.203, 'UTC': '2026-12-31 23:09:59'},
  'EURUSD': {'Exrate': 1.05, 'UTC': '2027-01-01 04:09:44'},
  // A currency long gone.
  'USDITL': {'Exrate': 1700.272217, 'UTC': '2017-02-24 19:34:31'},
  ...other,
};

/// Answers with [body], or that it is down; keeps what it was asked.
final class _Source implements MarketTransport {
  String? body = jsonEncode(pairs());
  final asked = <Uri>[];

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked.add(uri);
    final body = this.body;
    return body == null
        ? const MarketResponse(503, '')
        : MarketResponse(200, body);
  }
}

void main() {
  final noon = UtcInstant(DateTime.utc(2027, 1, 1, 6, 30));
  Map<String, RateNow> read(Object? reply) =>
      readRatesNow(reply, now: noon, maximumAge: const Duration(days: 4));
  UtcInstant at(String text) => UtcInstant(DateTime.parse(text));

  test('each is turned into NT\$ through the dollar, as of the earlier of '
      'the two trades: no newer than the older of what it is made of', () {
    final rates = read(pairs());
    expect(rates.keys, {'USD', 'JPY', 'PLN'});
    expect(rates['USD'], (worth: 33.114, at: at('2026-12-31T23:18:56Z')));
    // 33.114 / 162.55 = 0.2037157..., 33.114 / 4.203 = 7.878658...
    expect(rates['JPY'], (worth: 0.203716, at: at('2026-12-31T23:18:56Z')));
    expect(rates['PLN'], (worth: 7.87866, at: at('2026-12-31T23:09:59Z')));
  });

  test('one old, ahead of its time or that does not read is left out '
      'alone', () {
    final rates = read(
      pairs({
        'USDEUR': {'Exrate': 0.95, 'UTC': '2026-12-28 06:29:59'},
        'USDGBP': {'Exrate': 0.79, 'UTC': '2026-12-28 06:30:00'},
        'USDCHF': {'Exrate': 0.87, 'UTC': '2027-01-01 06:40:01'},
        'USDAUD': {'Exrate': 1.54, 'UTC': '2027-01-01 06:40:00'},
        'USDNZD': {'Exrate': 0, 'UTC': '2027-01-01 06:00:00'},
        'USDCAD': {'Exrate': '1.44', 'UTC': '2027-01-01 06:00:00'},
        'USDSEK': {'Exrate': 10.6, 'UTC': 'today'},
        'USDNOK': {'Exrate': 10.0, 'UTC': '0000-00-00 00:00:00'},
        'USDDKK': 7.1,
      }),
    );
    expect(rates.keys, {'USD', 'JPY', 'PLN', 'GBP', 'AUD'});
  });

  test('without the dollar in NT\$ there is nothing to turn by', () {
    for (final reply in [
      null,
      const <Object?>[],
      const <String, Object?>{},
      pairs({'USDTWD': null}),
      pairs({
        'USDTWD': {'Exrate': 33.1, 'UTC': '2026-12-20 06:00:00'},
      }),
    ]) {
      expect(() => read(reply), throwsFormatException, reason: '$reply');
    }
  });

  group('the gateway', () {
    late DateTime now;
    late _Source source;
    late MarketDataGateway gateway;
    setUp(() {
      now = noon.value;
      source = _Source();
      gateway = MarketDataGateway(transport: source, clock: () => now);
    });

    test('asks the same of everyone, and again only once the rates it has '
        'are of a while ago', () async {
      final got = await gateway.ratesNow();
      expect(got.state, MarketState.available);
      expect(got.value!['JPY']!.worth, 0.203716);
      expect('${source.asked.single}', 'https://tw.rter.info/capi.php');
      now = now.add(MarketDataGateway.nowGap - const Duration(seconds: 1));
      await gateway.ratesNow();
      expect(source.asked, hasLength(1));
      now = now.add(const Duration(seconds: 1));
      await gateway.ratesNow();
      expect(source.asked, hasLength(2));
    });

    test('a source that is down, or another page in its place, leaves those '
        'had before, stale', () async {
      await gateway.ratesNow();
      for (final body in [null, '[]', '<html></html>']) {
        now = now.add(const Duration(hours: 1));
        source.body = body;
        final got = await gateway.ratesNow();
        expect(got.state, MarketState.stale, reason: '$body');
        expect(got.value, isNotNull, reason: '$body');
        expect(
          got.reason,
          body == null ? 'Request failed' : 'Bad board',
          reason: '$body',
        );
      }
    });
  });
}
