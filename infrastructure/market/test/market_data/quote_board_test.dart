import 'dart:convert';

import 'package:core/foundation_values.dart';
import 'package:market/market_data.dart';
import 'package:test/test.dart';

final class _Transport implements MarketTransport {
  _Transport(this.handle);

  final Future<MarketResponse> Function(Uri) handle;
  final requests = <Uri>[];

  @override
  Future<MarketResponse> get(Uri uri) {
    requests.add(uri);
    return handle(uri);
  }
}

/// A quote board reply in its shape: `msgArray` of rows, each with the
/// code (`c`), name (`n`), last trade (`z`), close before (`y`) and the
/// date (`d`, yyyymmdd); the side it is not traded on has no row.
String reply(List<Map<String, Object?>> rows) =>
    jsonEncode({'msgArray': rows, 'rtcode': '0000', 'rtmessage': 'OK'});

Map<String, Object?> row(
  String code, {
  String z = '1085.0000',
  String y = '1070.0000',
  String d = '20261218',
  String n = '台積電',
}) => {'c': code, 'n': n, 'z': z, 'y': y, 'd': d, 'ex': 'tse', 't': '13:30:00'};

void main() {
  // 2026-12-18 15:00 in Taipei: that day's session is over.
  late DateTime now;
  setUp(() => now = DateTime.utc(2026, 12, 18, 7));

  MarketDataGateway gateway(_Transport transport) => MarketDataGateway(
    transport: transport,
    clock: () => now,
    pause: (_) async {},
  );

  /// What the board says of [code] alone.
  Future<MarketResult<StockClose>> one(
    MarketDataGateway gateway,
    String code,
  ) async => (await gateway.boardCloses([code]))[code]!;

  test('asks for the one code as listed and as over the counter', () {
    final uri = MarketDataGateway.misUri(['6488']);
    expect(uri.host, 'mis.twse.com.tw');
    expect(uri.scheme, 'https');
    expect(uri.queryParameters['ex_ch'], 'tse_6488.tw|otc_6488.tw');
  });

  test('a finished session\'s last trade is the close, exactly', () async {
    final transport = _Transport(
      (_) async => MarketResponse(200, reply([row('2330')])),
    );
    final result = await one(gateway(transport), '2330');
    expect(result.state, MarketState.available);
    final close = result.value!;
    expect(close.decimalPrice, '1085.0000');
    expect(close.decimalChange, '15.0000');
    expect(close.asOf, BusinessDate(2026, 12, 18));
    expect(close.name, '台積電');
  });

  test('a fall and differing scales give an exact signed change', () async {
    final transport = _Transport(
      (_) async => MarketResponse(
        200,
        reply([row('6488', z: '410.5', y: '412.00', n: '環球晶')]),
      ),
    );
    final close = (await one(gateway(transport), '6488')).value!;
    expect(close.decimalPrice, '410.5');
    expect(close.decimalChange, '-1.50');
    final cent = _Transport(
      (_) async => MarketResponse(200, reply([row('0050', z: '0.99', y: '1')])),
    );
    expect((await one(gateway(cent), '0050')).value!.decimalChange, '-0.01');
  });

  test('a session still under way gives no close', () async {
    // 11:00 in Taipei on the board's day.
    now = DateTime.utc(2026, 12, 18, 3);
    final transport = _Transport(
      (_) async => MarketResponse(200, reply([row('2330')])),
    );
    final result = await one(gateway(transport), '2330');
    expect(result.state, MarketState.missing);
    expect(result.value, isNull);
  });

  test('yesterday\'s close stands while today\'s session runs', () async {
    // 11:00 in Taipei the next day; the board still shows the 18th.
    now = DateTime.utc(2026, 12, 19, 3);
    final transport = _Transport(
      (_) async => MarketResponse(200, reply([row('2330')])),
    );
    final result = await one(gateway(transport), '2330');
    expect(result.state, MarketState.available);
    expect(result.value!.asOf, BusinessDate(2026, 12, 18));
  });

  test('no trade, no row, or a date ahead is no close', () async {
    for (final rows in [
      [row('2330', z: '-')],
      [row('2317')],
      <Map<String, Object?>>[],
      [row('2330', d: '20261219')],
    ]) {
      final transport = _Transport(
        (_) async => MarketResponse(200, reply(rows)),
      );
      final result = await one(gateway(transport), '2330');
      expect(result.state, MarketState.missing, reason: '$rows');
    }
  });

  test('an old close is stale', () async {
    final transport = _Transport(
      (_) async => MarketResponse(200, reply([row('2330', d: '20261201')])),
    );
    final result = await one(gateway(transport), '2330');
    expect(result.state, MarketState.stale);
    expect(result.value!.asOf, BusinessDate(2026, 12, 1));
  });

  test('a page that is not the board fails, and is asked again', () async {
    var body = '因為安全性考量，您所執行的頁面無法呈現。';
    final transport = _Transport((_) async => MarketResponse(200, body));
    final board = gateway(transport);
    final first = await one(board, '2330');
    expect(first.state, MarketState.failed);
    expect(first.unreached, isTrue);
    for (final bad in [
      jsonEncode({'msgArray': 'x'}),
      jsonEncode([1, 2]),
      reply([row('2330', d: '2026-12-18')]),
      reply([row('2330', z: '1,0x5')]),
    ]) {
      body = bad;
      now = now.add(const Duration(minutes: 2));
      final result = await one(board, '2330');
      expect(result.state, MarketState.failed, reason: bad);
      expect(result.value, isNull);
    }
  });

  test(
    'a refused request fails, a code it cannot ask is unsupported',
    () async {
      final transport = _Transport((_) async => const MarketResponse(403, ''));
      final result = await one(gateway(transport), '2330');
      expect(result.state, MarketState.failed);
      expect(result.unreached, isTrue);
      final none = await one(gateway(transport), 'AAPL');
      expect(none.state, MarketState.unsupported);
    },
  );

  test('a board not reached again gives the close it had, and says it was '
      'not reached', () async {
    var down = false;
    final transport = _Transport(
      (_) async => down
          ? const MarketResponse(503, '')
          : MarketResponse(200, reply([row('2330'), row('2454', z: '-')])),
    );
    final board = gateway(transport);
    final had = await board.boardCloses(['2330', '2454']);
    expect(had['2330']!.unreached, isFalse);
    down = true;
    now = now.add(const Duration(minutes: 21));
    final kept = await board.boardCloses(['2330', '2454']);
    expect(transport.requests, hasLength(2));
    expect(kept['2330']!.state, MarketState.stale);
    expect(kept['2330']!.value!.decimalPrice, '1085.0000');
    expect(kept['2330']!.unreached, isTrue);
    // Not said to have no close: it may have one by now.
    expect(kept['2454']!.unreached, isTrue);
  });

  test('one reply is shared for 20 minutes', () async {
    final transport = _Transport(
      (_) async => MarketResponse(200, reply([row('2330')])),
    );
    final board = gateway(transport);
    await one(board, '2330');
    await one(board, '2330');
    expect(transport.requests, hasLength(1));
  });

  group('several stocks at once', () {
    /// A board that has every stock it is asked for, at 10.
    Future<MarketResponse> all(Uri uri) async => MarketResponse(
      200,
      reply([
        for (final channel in uri.queryParameters['ex_ch']!.split('|'))
          if (channel.startsWith('tse_'))
            row(channel.substring(4, channel.length - 3), z: '10', y: '9'),
      ]),
    );

    test('are one request, each asked as listed and over the '
        'counter', () async {
      final transport = _Transport(all);
      final found = await gateway(transport).boardCloses(['2330', '6488']);
      expect(
        transport.requests.single.queryParameters['ex_ch'],
        ['tse_2330.tw', 'otc_2330.tw', 'tse_6488.tw', 'otc_6488.tw'].join('|'),
      );
      expect(found.keys, ['2330', '6488']);
      expect(found['6488']!.value!.decimalPrice, '10');
    });

    test('past twenty are asked for in turn, the next only once the last '
        'is answered and a while has passed', () async {
      final order = <String>[];
      final transport = _Transport((uri) async {
        order.add('asked');
        final response = await all(uri);
        order.add('answered');
        return response;
      });
      final found = await MarketDataGateway(
        transport: transport,
        clock: () => now,
        pause: (gap) async => order.add('${gap.inSeconds} s'),
      ).boardCloses([for (var i = 0; i < 45; i++) '${1101 + i}']);
      // 45 = 20 + 20 + 5.
      expect(found, hasLength(45));
      expect(transport.requests, hasLength(3));
      expect(order, [
        for (var i = 0; i < 3; i++) ...['asked', 'answered', '2 s'],
      ]);
    });

    test('a request refused is the last one: the rest are not sent, and '
        'none is said to have no close', () async {
      final transport = _Transport((_) async => const MarketResponse(403, ''));
      final found = await gateway(transport)
          .boardCloses([for (var i = 0; i < 45; i++) '${1101 + i}']);
      expect(transport.requests, hasLength(1));
      expect(found, hasLength(45));
      expect(found.values.every((r) => r.unreached), isTrue);
    });

    test('a row that cannot be read costs the others nothing', () async {
      final transport = _Transport(
        (_) async => MarketResponse(
          200,
          reply([row('2317', d: 'soon'), row('2330'), row('2454', z: '-')]),
        ),
      );
      final found = await gateway(transport)
          .boardCloses(['2317', '2330', '2454']);
      expect(found['2317']!.state, MarketState.failed);
      expect(found['2317']!.unreached, isTrue);
      expect(found['2330']!.value!.decimalPrice, '1085.0000');
      // The board answered, and has no close of it: not unreached.
      expect(found['2454']!.state, MarketState.missing);
      expect(found['2454']!.unreached, isFalse);
    });
  });
}
