import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/persistence/market_sync.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

/// The exchanges' day lists, TWSE's month report and its quote board as
/// the test has them now.
final class _Sources implements MarketTransport {
  /// TWSE's day list; null when it cannot be reached.
  String? daily = '[]';

  /// The quote board's rows for the code asked.
  List<Map<String, Object?>> board = [];
  var boardAsked = 0;

  @override
  Future<MarketResponse> get(Uri uri) async {
    if (uri.host == MarketDataGateway.misHost) {
      boardAsked++;
      return MarketResponse(200, jsonEncode({'msgArray': board}));
    }
    if (uri == MarketDataGateway.twseUri) {
      final list = daily;
      if (list == null) throw const SocketException('down');
      return MarketResponse(200, list);
    }
    if (uri == MarketDataGateway.tpexUri) {
      return const MarketResponse(200, '[]');
    }
    // TWSE's month report: no trade of it.
    if (uri.host == MarketDataGateway.twseHistoryHost) {
      return const MarketResponse(200, '{"stat":"很抱歉，沒有符合條件的資料!"}');
    }
    return const MarketResponse(404, '');
  }
}

Map<String, Object?> _row(String code, String last, String day) => {
  'c': code,
  'n': '台積電',
  'z': last,
  'y': '1230.00',
  'd': day,
};

/// TWSE's quote board, the second of the three layers of a close: asked
/// only when the day lists have none or an old one.
void main() {
  late _Sources sources;
  // 15:00 in Taipei on 2026-09-30: the day's session is over.
  var now = DateTime.utc(2026, 9, 30, 7);

  Future<SqlLedgerDataSource> source() async {
    final directory = Directory.systemTemp.createTempSync('board-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final vault = LedgerVault(
      directory,
      codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
    );
    final (open, _) = await vault.create('market password');
    addTearDown(open.close);
    return SqlLedgerDataSource(
      open.store,
      clock: FixedClock(UtcInstant(now)),
      market: MarketDataGateway(
        transport: sources,
        clock: () => now,
        pause: (_) async {},
      ),
    );
  }

  double? price(SqlLedgerDataSource data, String code) => [
    for (final h in data.market().holdings)
      if (h.code == code) h.price,
  ].firstOrNull;

  setUp(() {
    sources = _Sources();
    now = DateTime.utc(2026, 9, 30, 7);
  });

  test('a close on no day list is taken from the board', () async {
    sources.board = [_row('2330', '1,240.00', '20260930')];
    final data = await source();
    expect(await data.refreshQuotes(['2330']), isTrue);
    expect(data.unquoted, isEmpty);
    expect(price(data, '2330'), 1240);
    expect(data.market().days['2330'], DateTime.utc(2026, 9, 30));
  });

  test('the day lists first: a close on them does not ask the board', () async {
    sources.daily =
        '[{"Date":"1150930","Code":"2330","ClosingPrice":"1,234.50"}]';
    sources.board = [_row('2330', '1,240.00', '20260930')];
    final data = await source();
    expect(await data.refreshQuotes(['2330']), isTrue);
    expect(price(data, '2330'), 1234.5);
    expect(sources.boardAsked, 0);
  });

  test('the day lists out of reach: a newer close from the board stands '
      'in for the one kept', () async {
    sources.daily =
        '[{"Date":"1150929","Code":"2330","ClosingPrice":"1,234.50"}]';
    final data = await source();
    expect(await data.refreshQuotes(['2330']), isTrue);
    sources.daily = null;
    sources.board = [_row('2330', '1,240.00', '20260930')];
    now = now.add(const Duration(hours: 1));
    expect(await data.refreshQuotes(['2330']), isTrue);
    expect(price(data, '2330'), 1240);
    expect(data.exchangesUnreachable, isFalse);
  });

  test('a session under way gives no close: none is said found', () async {
    // 11:00 in Taipei.
    now = DateTime.utc(2026, 9, 30, 3);
    sources.board = [_row('2330', '1,240.00', '20260930')];
    final data = await source();
    await data.refreshQuotes(['2330']);
    expect(price(data, '2330'), isNull);
    expect(data.unquoted, ['2330']);
  });

  group('over an exchange\'s old close (boardAgrees)', () {
    StockClose close(String price, BusinessDate day) => StockClose(
      symbol: '2330',
      decimalPrice: price,
      asOf: day,
      fetchedAt: UtcInstant(DateTime.utc(2026, 9, 30)),
    );
    final older = BusinessDate(2026, 9, 20);
    final newer = BusinessDate(2026, 9, 30);

    test('newer and within 15% is taken', () {
      expect(
        MarketSync.boardAgrees(close('1100', newer), close('1000', older)),
        isTrue,
      );
      expect(
        MarketSync.boardAgrees(close('850', newer), close('1000', older)),
        isTrue,
      );
    });

    test('more than 15% away, or not newer, the exchange\'s stands', () {
      expect(
        MarketSync.boardAgrees(close('1151', newer), close('1000', older)),
        isFalse,
      );
      expect(
        MarketSync.boardAgrees(close('849', newer), close('1000', older)),
        isFalse,
      );
      expect(
        MarketSync.boardAgrees(close('1000', older), close('1000', older)),
        isFalse,
      );
    });
  });
}
