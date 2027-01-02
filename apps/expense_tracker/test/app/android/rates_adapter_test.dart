import 'dart:convert';

import 'package:expense_tracker/src/app/android/rates_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';

/// Answers with [body], or that it is down.
final class _Site implements MarketTransport {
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
  late DateTime clock;
  late _Site site;
  late GatewayRatePort port;

  setUp(() {
    clock = DateTime.utc(2026, 12, 25, 9);
    site = _Site();
    port = GatewayRatePort(
      MarketDataGateway(transport: site, clock: () => clock),
    );
  });

  String page(String day) => jsonEncode([
    {'date': day, 'base': 'EUR', 'quote': 'TWD', 'rate': 35.0},
    {'date': day, 'base': 'EUR', 'quote': 'JPY', 'rate': 175.0},
  ]);

  test('the rates of the moment, of today, each with when it was', () async {
    final today = DateTime.utc(2026, 12, 25);
    site.body = jsonEncode({
      'USDTWD': {'Exrate': 32.0, 'UTC': '2026-12-25 08:30:00'},
      'USDJPY': {'Exrate': 160.0, 'UTC': '2026-12-25 08:55:00'},
      'USDEUR': {'Exrate': 0.9, 'UTC': '2026-12-25 08:55:00'},
    });
    final now = await port.now(today, ['JPY', 'USD', 'GBP']);
    expect(now.day, today);
    expect(now.worth, {'JPY': 0.2, 'USD': 32.0});
    expect(now.at, {
      // Through the dollar, last traded in NT$ at 8:30.
      'JPY': DateTime.utc(2026, 12, 25, 8, 30),
      'USD': DateTime.utc(2026, 12, 25, 8, 30),
    });
    expect(site.asked.single.host, 'tw.rter.info');

    // Those of an earlier time are not given as of now.
    clock = clock.add(const Duration(hours: 1));
    site.body = null;
    await expectLater(port.now(today, ['JPY']), throwsStateError);
  });

  test('the days as the module reads them', () async {
    site.body = page('2026-12-24');
    final (:days, :old) = await port.since(DateTime.utc(2026, 12, 15), ['JPY']);
    expect(days.single.day, DateTime.utc(2026, 12, 24));
    expect(days.single.worth['JPY'], 0.2);
    expect(old, isFalse);
    expect(site.asked.single.queryParameters['from'], '2026-12-15');
  });

  test('with the site down, those of before are told to be old; with none, '
      'it throws', () async {
    final from = DateTime.utc(2026, 12, 15);
    await expectLater(port.since(from, ['JPY']), throwsStateError);
    clock = clock.add(const Duration(hours: 2));
    site.body = page('2026-12-24');
    await port.since(from, ['JPY']);
    clock = clock.add(const Duration(hours: 2));
    site.body = null;
    final (:days, :old) = await port.since(from, ['JPY']);
    expect((days.single.worth['JPY'], old), (0.2, true));
  });
}
