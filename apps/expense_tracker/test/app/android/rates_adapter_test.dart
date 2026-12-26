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
  late DateTime now;
  late _Site site;
  late GatewayRatePort port;

  setUp(() {
    now = DateTime.utc(2026, 12, 25, 9);
    site = _Site();
    port = GatewayRatePort(
      MarketDataGateway(transport: site, clock: () => now),
    );
  });

  String page(String day) => jsonEncode([
    {'date': day, 'base': 'EUR', 'quote': 'TWD', 'rate': 35.0},
    {'date': day, 'base': 'EUR', 'quote': 'JPY', 'rate': 175.0},
  ]);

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
    now = now.add(const Duration(hours: 2));
    site.body = page('2026-12-24');
    await port.since(from, ['JPY']);
    now = now.add(const Duration(hours: 2));
    site.body = null;
    final (:days, :old) = await port.since(from, ['JPY']);
    expect((days.single.worth['JPY'], old), (0.2, true));
  });
}
