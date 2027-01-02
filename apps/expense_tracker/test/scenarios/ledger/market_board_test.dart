import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/persistence/market_rows.dart'
    show checkMarketRow, marketShelf, typedRow, typedShelf;
import 'package:expense_tracker/src/core/ledger/persistence/market_sync.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';
import 'package:storage/storage.dart' show EncryptedDatabase;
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
/// only when the day lists have none or one of an earlier session (when
/// it is asked, and when not, through a day: `late_closes_test.dart`).
void main() {
  late _Sources sources;
  late EncryptedDatabase store;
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
    store = open.store;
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

  /// The same book opened again on [now]'s day, as on a later day.
  Future<SqlLedgerDataSource> source2(SqlLedgerDataSource _) async =>
      SqlLedgerDataSource(
        store,
        clock: FixedClock(UtcInstant(now)),
        market: MarketDataGateway(
          transport: sources,
          clock: () => now,
          pause: (_) async {},
        ),
      );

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
    // 11:00 in Taipei: the last session's close is on the list.
    now = DateTime.utc(2026, 9, 30, 3);
    sources.daily =
        '[{"Date":"1150929","Code":"2330","ClosingPrice":"1,234.50"}]';
    final before = await source();
    expect(await before.refreshQuotes(['2330']), isTrue);
    expect(sources.boardAsked, 0);
    sources.daily = null;
    sources.board = [_row('2330', '1,240.00', '20260930')];
    // 16:00: the day's session is over.
    now = now.add(const Duration(hours: 5));
    final data = await source2(before);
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

  group('a price typed by hand, the third layer', () {
    test('stands for a stock no source has a close of, dated today, with '
        'no move', () async {
      final data = await source();
      await data.refreshQuotes(['2330']);
      expect(data.unquoted, ['2330']);
      await data.typeClose('2330', 1250);
      final market = data.market();
      expect(price(data, '2330'), 1250);
      expect(market.typed, {'2330'});
      expect(market.days['2330'], DateTime.utc(2026, 9, 30));
      expect(market.moves.containsKey('2330'), isFalse);
      // Read again as the book opens: the same.
      final ledger = await data.load();
      expect(ledger.marketData.typedQuotes, {'2330'});
      expect(ledger.holding('2330'), isNull);
      expect(ledger.holdings.hasQuote('2330'), isTrue);
    });

    test('gives way to a close fetched for its day', () async {
      final data = await source();
      await data.typeClose('2330', 1250);
      sources.daily =
          '[{"Date":"1150930","Code":"2330","ClosingPrice":"1,234.50"}]';
      expect(await data.refreshQuotes(['2330']), isTrue);
      expect(price(data, '2330'), 1234.5);
      expect(data.market().typed, isEmpty);
    });

    test('stands over a close older than its day, and is not what a fetch '
        'is weighed by', () async {
      sources.daily =
          '[{"Date":"1150929","Code":"2330","ClosingPrice":"1,234.50"}]';
      final data = await source();
      await data.refreshQuotes(['2330']);
      // Typed ten times off: a slip of the finger.
      await data.typeClose('2330', 12345);
      expect(price(data, '2330'), 12345);
      // The next day's close is weighed against the 9/29 close kept, not
      // the price typed: taken, and the typed one gives way.
      now = DateTime.utc(2026, 10, 1, 7);
      sources.daily =
          '[{"Date":"1151001","Code":"2330","ClosingPrice":"1,240.00"}]';
      final next = await source2(data);
      expect(await next.refreshQuotes(['2330']), isTrue);
      expect(next.doubtfulCloses, isEmpty);
      expect(price(next, '2330'), 1240);
      expect(next.market().typed, isEmpty);
    });

    test('a price that is not one is refused', () async {
      final data = await source();
      for (final bad in [0.0, -1.0, double.nan, double.infinity]) {
        expect(() => data.typeClose('2330', bad), throwsArgumentError);
      }
    });

    test('kept on a shelf of their own, which a backup restores: never '
        'among the market rows a version before them refuses', () async {
      final data = await source();
      await data.typeClose('2330', 1250);
      expect(store.row(marketShelf, typedRow), isNull);
      final kept = store.row(typedShelf, typedRow)!.body;
      SqlLedgerDataSource.check(typedShelf, typedRow, kept);
      expect(
        () => SqlLedgerDataSource.check(marketShelf, typedRow, kept),
        throwsFormatException,
      );
    });

    test('a typed row that cannot be read is refused by the restore '
        'check', () {
      expect(
        () => checkMarketRow(typedRow, {
          'prices': {'2330': -1},
          'on': {'2330': '2026-09-30'},
        }),
        throwsFormatException,
      );
      expect(
        () => checkMarketRow(typedRow, {
          'prices': {'2330': 10},
        }),
        throwsFormatException,
      );
      checkMarketRow(typedRow, {
        'prices': {'2330': 10},
        'on': {'2330': '2026-09-30'},
      });
    });
  });
}
