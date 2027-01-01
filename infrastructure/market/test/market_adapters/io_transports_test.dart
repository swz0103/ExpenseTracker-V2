import 'package:market/market_adapters.dart';
import 'package:test/test.dart';

/// The checks run before any connection opens, so no network is needed.
void main() {
  test('only HTTPS to the seven market data hosts', () {
    for (final uri in [
      'https://example.com/v1/exchangeReport/STOCK_DAY_ALL',
      'http://openapi.twse.com.tw/v1/exchangeReport/STOCK_DAY_ALL',
      'https://api.frankfurter.dev.example.com/v2/rates',
    ]) {
      expect(
        () => const IoMarketTransport().get(Uri.parse(uri)),
        throwsArgumentError,
        reason: uri,
      );
    }
    expect(IoMarketTransport.hosts, {
      'openapi.twse.com.tw',
      'www.tpex.org.tw',
      'api.frankfurter.dev',
      'tw.rter.info',
      'openapi.taifex.com.tw',
      'www.twse.com.tw',
      'mis.twse.com.tw',
    });
  });
}
