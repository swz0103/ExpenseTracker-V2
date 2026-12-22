import 'package:market/market_adapters.dart';
import 'package:test/test.dart';

/// The checks run before any connection opens, so no network is needed.
void main() {
  test('only HTTPS to the four market data hosts', () {
    for (final uri in [
      'https://example.com/v1/exchangeReport/STOCK_DAY_ALL',
      'http://openapi.twse.com.tw/v1/exchangeReport/STOCK_DAY_ALL',
      'https://rate.bot.com.tw.example.com/xrt/flcsv/0/day',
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
      'rate.bot.com.tw',
      'www.twse.com.tw',
      'mis.twse.com.tw',
    });
  });

  test('the bank board\'s posting time is read from its file name, on '
      'Taipei\'s clock', () {
    expect(
      IoMarketTransport.postedAtOf(
        'attachment; filename=ExchangeRate@202612181600.csv',
      ),
      DateTime.utc(2026, 12, 18, 8),
    );
    for (final disposition in [
      null,
      'attachment; filename=rates.csv',
      'attachment; filename=ExchangeRate@202613181600.csv',
      'attachment; filename=ExchangeRate@202602301600.csv',
      'attachment; filename=ExchangeRate@202612182600.csv',
    ]) {
      expect(IoMarketTransport.postedAtOf(disposition), isNull);
    }
  });
}
