import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:market/market_data.dart';

/// Android and desktop transport: HTTPS to the five known hosts only, no
/// redirects, a ten-second budget per phase, [deadline] for the whole
/// reply and a capped body.
final class IoMarketTransport implements MarketTransport {
  const IoMarketTransport({
    this.deadline = MarketDataGateway.defaultListDeadline,
  });

  /// The most a whole request may take, the body's last byte included: a
  /// host that sends a little every few seconds does not keep the
  /// connection open for minutes.
  final Duration deadline;

  static final hosts = {
    MarketDataGateway.twseUri.host,
    MarketDataGateway.tpexUri.host,
    MarketDataGateway.bankRatesUri.host,
    MarketDataGateway.twseHistoryHost,
    MarketDataGateway.misHost,
  };

  @override
  Future<MarketResponse> get(Uri uri) async {
    if (uri.scheme != 'https' || !hosts.contains(uri.host)) {
      throw ArgumentError.value(uri, 'uri', 'Not a market data host');
    }
    const timeout = Duration(seconds: 10);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await _read(client, uri, timeout).timeout(deadline);
    } finally {
      // Also ends a read still going when [deadline] passed.
      client.close(force: true);
    }
  }

  static Future<MarketResponse> _read(
    HttpClient client,
    Uri uri,
    Duration timeout,
  ) async {
    final request = await client.getUrl(uri).timeout(timeout);
    request.followRedirects = false;
    const accept = 'application/json, text/csv';
    request.headers.set(HttpHeaders.acceptHeader, accept);
    request.headers.set(HttpHeaders.userAgentHeader, 'ExpenseTracker-V2');
    final response = await request.close().timeout(timeout);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      bytes.add(chunk);
      if (bytes.length > marketResponseLimit) {
        throw const FormatException('Market response too large');
      }
    }
    return MarketResponse(
      response.statusCode,
      utf8.decode(bytes.takeBytes()),
      postedAt: postedAtOf(response.headers.value('content-disposition')),
    );
  }

  /// The time in a file name such as `ExchangeRate@202612181600.csv`, the
  /// name the Bank of Taiwan gives its board: when it posted it, on
  /// Taipei's clock, as an instant. Null when [disposition] names none.
  static DateTime? postedAtOf(String? disposition) {
    final match = RegExp(r'@(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})\b')
        .firstMatch(disposition ?? '');
    if (match == null) return null;
    final [year, month, day, hour, minute] = [
      for (var i = 1; i <= 5; i++) int.parse(match[i]!),
    ];
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    if (hour > 23 || minute > 59) return null;
    final taipei = DateTime.utc(year, month, day, hour, minute);
    if (taipei.day != day) return null;
    return taipei.subtract(taipeiOffset);
  }
}
