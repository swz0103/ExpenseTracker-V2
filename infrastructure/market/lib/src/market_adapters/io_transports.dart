import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:market/market_data.dart';

/// Android and desktop transport: HTTPS to the seven known hosts only, no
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
    MarketDataGateway.ratesUri.host,
    MarketDataGateway.nowUri.host,
    MarketDataGateway.spareRatesUri.host,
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
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    request.headers.set(HttpHeaders.userAgentHeader, 'ExpenseTracker-V2');
    final response = await request.close().timeout(timeout);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      bytes.add(chunk);
      if (bytes.length > marketResponseLimit) {
        throw const FormatException('Market response too large');
      }
    }
    return MarketResponse(response.statusCode, utf8.decode(bytes.takeBytes()));
  }
}
