import 'dart:convert';

import 'package:core/foundation_values.dart';
import 'package:market/market_data.dart';
import 'package:market/src/market_data/rate_days.dart';
import 'package:test/test.dart';

/// Rows as Frankfurter writes them: on each day, what one euro is in each
/// currency.
String page(Map<String, Map<String, Object?>> days) => jsonEncode([
  for (final MapEntry(key: day, value: perEuro) in days.entries)
    for (final MapEntry(key: code, value: rate) in perEuro.entries)
      {'date': day, 'base': 'EUR', 'quote': code, 'rate': rate},
]);

/// Answers with [body], or that it is down; keeps what it was asked.
final class _Source implements MarketTransport {
  String? body;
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
  final today = BusinessDate(2026, 12, 26);
  List<RateDay> read(String body) =>
      readRateDays(jsonDecode(body), today: today);

  test('each day is turned into NT\$ through its own euro, oldest first', () {
    final days = read(
      page({
        '2026-12-25': {'JPY': 173.11, 'TWD': 35.348, 'VND': 27827},
        '2026-12-24': {'TWD': 35.349, 'JPY': 173.2},
        // Not all of the day's banks have written yet.
        '2026-12-26': {'JPY': 173.3},
      }),
    );
    expect(
      [for (final d in days) d.day],
      [BusinessDate(2026, 12, 24), BusinessDate(2026, 12, 25)],
    );
    // 35.348 / 173.11 = 0.2041938..., 35.348 / 27827 = 0.001270277...
    expect(days.last.worth, {
      'EUR': 35.348,
      'JPY': 0.204194,
      'VND': 0.00127028,
    });
    expect(days.first.worth, {'EUR': 35.349, 'JPY': 0.204094});
  });

  test('no day is after today in Taipei', () {
    final days = read(
      page({
        '2026-12-26': {'TWD': 35.3},
        '2026-12-27': {'TWD': 35.4},
      }),
    );
    expect(days.single.day, today);
  });

  test('a day after today leaves out itself alone, not what comes after '
      'it on the page', () {
    final days = read(
      page({
        '2026-12-27': {'TWD': 35.4},
        '2026-12-25': {'TWD': 35.3},
      }),
    );
    expect(days.single.day, BusinessDate(2026, 12, 25));
    expect(days.single.worth, {'EUR': 35.3});
  });

  test('a page that is no run of days is refused', () {
    for (final body in [
      '{}',
      '[]',
      '[1]',
      // Nothing to turn the others into NT\$ by.
      page({
        '2026-12-25': {'USD': 1.0689},
      }),
      page({
        '2026-12-25': {'TWD': 0},
      }),
      page({
        'today': {'TWD': 35.3},
      }),
      page({
        '2026-13-01': {'TWD': 35.3},
      }),
      '[{"date":"2026-12-25","base":"USD","quote":"TWD","rate":33.0}]',
      '[{"date":"2026-12-25","base":"EUR","rate":35.0}]',
    ]) {
      expect(() => read(body), throwsFormatException, reason: body);
    }
  });

  group('the gateway', () {
    late DateTime now;
    late _Source source;
    late MarketDataGateway gateway;
    final from = BusinessDate(2026, 12, 16);
    setUp(() {
      now = DateTime.utc(2026, 12, 26, 4);
      source = _Source()
        ..body = page({
          '2026-12-25': {'TWD': 35.348, 'JPY': 173.11},
        });
      gateway = MarketDataGateway(transport: source, clock: () => now);
    });

    test('asks for those currencies since that day, in euros', () async {
      final got = await gateway.rateDays(const ['JPY', 'EUR', 'TWD'], from);
      expect(got.state, MarketState.available);
      expect(got.value!.single.worth.keys, {'EUR', 'JPY'});
      expect(
        '${source.asked.single}',
        'https://api.frankfurter.dev/v2/rates'
            '?base=EUR&quotes=TWD%2CJPY&from=2026-12-16',
      );
      // The same again within a while is not asked twice.
      await gateway.rateDays(const ['JPY', 'EUR', 'TWD'], from);
      expect(source.asked, hasLength(1));
    });

    test('a source that is down leaves the days had before, stale', () async {
      await gateway.rateDays(const ['JPY'], from);
      now = now.add(const Duration(hours: 1));
      source.body = null;
      final old = await gateway.rateDays(const ['JPY'], from);
      expect(old.state, MarketState.stale);
      expect(old.value, hasLength(1));
      expect(old.reason, 'Request failed');
      final none = await gateway.rateDays(const ['USD'], from);
      expect(none.state, MarketState.failed);
      expect(none.value, isNull);
    });

    test('a page that does not read says so', () async {
      source.body = '[]';
      final got = await gateway.rateDays(const ['JPY'], from);
      expect((got.state, got.reason), (MarketState.failed, 'Bad board'));
    });
  });
}
