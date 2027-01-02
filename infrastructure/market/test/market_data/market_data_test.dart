import 'dart:async';
import 'dart:convert';

import 'package:core/foundation_values.dart';
import 'package:market/market_data.dart';
import 'package:test/test.dart';

const twseRows = '''[
  {"Date":"1150929","Code":"2330","Name":"台積電","ClosingPrice":"1,234.50","Change":"-5.5000"},
  {"Date":"1150929","Code":"0050","Name":"元大台灣50","ClosingPrice":"62.75"},
  {"Date":"1150929","Code":"2317","Name":"鴻海","ClosingPrice":"--"}
]''';

const tpexRows = '''[
  {"Date":"1150929","SecuritiesCompanyCode":"6488","CompanyName":"環球晶","Close":"410.50","Change":"+3.00"},
  {"Date":"1150929","SecuritiesCompanyCode":"00679B","Close":"28.10"}
]''';

final class FakeTransport implements MarketTransport {
  FakeTransport(this.handle);

  final Future<MarketResponse> Function(Uri) handle;
  final requests = <Uri>[];

  @override
  Future<MarketResponse> get(Uri uri) {
    requests.add(uri);
    return handle(uri);
  }
}

Listing instrument(String symbol, {Exchange market = Exchange.twse}) =>
    Listing(symbol, market: market);

void main() {
  late DateTime now;
  setUp(() => now = DateTime.utc(2026, 9, 30, 4));

  // Month reports' pacing is not waited out on the real clock; the tests
  // of the pacing pass their own pause.
  MarketDataGateway gateway(FakeTransport transport) => MarketDataGateway(
    transport: transport,
    clock: () => now,
    pause: (_) async {},
  );

  test('the market\'s day and close are Taipei\'s, over its midnight', () {
    // 23:59 and 00:00 in Taipei, both on 2026-12-31 in UTC.
    expect(
      marketDate(DateTime.utc(2026, 12, 31, 15, 59)),
      BusinessDate(2026, 12, 31),
    );
    expect(
      marketDate(DateTime.utc(2026, 12, 31, 16)),
      BusinessDate(2027, 1, 1),
    );
    // The same from a phone on another clock.
    expect(
      marketDate(DateTime.utc(2026, 12, 31, 16).toLocal()),
      BusinessDate(2027, 1, 1),
    );
    expect(marketClose, (hour: 14, minute: 30));
    expect(taipeiOffset, const Duration(hours: 8));
    // 14:30 in Taipei is 06:30 UTC, on the same date.
    expect(
      marketCloseOn(BusinessDate(2027, 1, 1)),
      DateTime.utc(2027, 1, 1, 6, 30),
    );
    expect(
      marketCloseOn(BusinessDate(2028, 2, 29)),
      DateTime.utc(2028, 2, 29, 6, 30),
    );
  });

  test('a list much larger than TPEx\'s at the end of 2026 is read, and '
      'one past the cap is not', () async {
    // TPEx's list of 2026-12-31 was 5,337,179 bytes, mostly of warrants,
    // whose number comes and goes: 9,000,000 is 1.7 times that.
    expect(marketResponseLimit, 16777216);
    Future<MarketState> read(int length) async {
      final market = gateway(
        FakeTransport(
          (_) async => MarketResponse(200, tpexRows.padRight(length)),
        ),
      );
      final found = await market.stockClose(
        instrument('6488', market: Exchange.tpex),
      );
      return found.state;
    }

    expect(await read(9000000), MarketState.available);
    expect(await read(16777216), MarketState.available);
    expect(await read(16777217), MarketState.failed);
  });

  test('TWSE and TPEx closes are exact and share one snapshot each', () async {
    String rows(Uri uri) =>
        uri == MarketDataGateway.twseUri ? twseRows : tpexRows;
    final transport = FakeTransport(
      (uri) async => MarketResponse(200, rows(uri)),
    );
    final market = gateway(transport);
    final tsmc = await market.stockClose(instrument('2330'));
    final etf = await market.stockClose(instrument('0050'));
    final otc = await market.stockClose(
      instrument('6488', market: Exchange.tpex),
    );
    final bond = await market.stockClose(
      instrument('00679B', market: Exchange.tpex),
    );
    expect(tsmc.state, MarketState.available);
    expect(tsmc.value!.decimalPrice, '1234.50');
    expect(tsmc.value!.asOf, BusinessDate(2026, 9, 29));
    expect(tsmc.value!.fetchedAt.value, now);
    expect((tsmc.value!.name, tsmc.value!.decimalChange), ('台積電', '-5.5000'));
    expect((otc.value!.name, otc.value!.decimalChange), ('環球晶', '3.00'));
    expect((etf.value!.name, etf.value!.decimalChange), ('元大台灣50', null));
    expect(etf.value!.decimalPrice, '62.75');
    expect(otc.value!.decimalPrice, '410.50');
    expect(bond.value!.decimalPrice, '28.10');
    expect(transport.requests, [
      MarketDataGateway.twseUri,
      MarketDataGateway.tpexUri,
    ]);
  });

  test('a list is had again after the clock is set back before it was '
      'had, not kept until it is that late again', () async {
    final transport = FakeTransport(
      (_) async => const MarketResponse(200, twseRows),
    );
    final market = gateway(transport);
    await market.stockClose(instrument('2330'));
    await market.stockClose(instrument('0050'));
    expect(transport.requests, hasLength(1));
    now = now.subtract(const Duration(days: 1));
    await market.stockClose(instrument('2330'));
    expect(transport.requests, hasLength(2));
  });

  test('receipts, notes, real estate trusts and a preferred share of six '
      'characters have a close, as the day lists write them', () async {
    String row(String code, String name, String close) =>
        '{"Date":"1150929","Code":"$code","SecuritiesCompanyCode":"$code",'
        '"Name":"$name","CompanyName":"$name",'
        '"ClosingPrice":"$close","Close":"$close"}';
    final transport = FakeTransport(
      (uri) async => MarketResponse(
        200,
        uri == MarketDataGateway.twseUri
            ? '[${row('910322', '康師傅-DR', '29.35')},'
                  '${row('020028', '元大特選電動車N', '15.84')},'
                  '${row('02001L', '富邦蘋果正二N', '71.15')},'
                  '${row('01001T', '土銀富邦R1', '10.78')},'
                  '${row('2887Z1', '台新新光己特', '19.70')}]'
            : '[${row('020025', '統一亞洲半導體N', '28.78')}]',
      ),
    );
    final market = gateway(transport);
    for (final (code, close, exchange) in [
      ('910322', '29.35', Exchange.twse),
      ('020028', '15.84', Exchange.twse),
      ('02001L', '71.15', Exchange.twse),
      ('01001T', '10.78', Exchange.twse),
      ('2887Z1', '19.70', Exchange.twse),
      ('020025', '28.78', Exchange.tpex),
    ]) {
      final found = await market.stockClose(instrument(code, market: exchange));
      expect(found.value?.decimalPrice, close, reason: code);
    }
    expect((await market.listedNames()).keys, hasLength(6));
  });

  test('the names of both day lists are had at once, and one list not had '
      'leaves only its own out', () async {
    var tpexDown = false;
    final transport = FakeTransport(
      (uri) async => uri == MarketDataGateway.twseUri
          ? const MarketResponse(200, twseRows)
          : tpexDown
          ? const MarketResponse(200, '<html>')
          : const MarketResponse(200, tpexRows),
    );
    final market = gateway(transport);
    // 2317 had no trade that day and is still one to choose; the bond ETF's
    // row has no name.
    expect(await market.listedNames(), {
      '2330': '台積電',
      '0050': '元大台灣50',
      '2317': '鴻海',
      '6488': '環球晶',
    });
    // The lists a close is read from: nothing more is asked.
    await market.stockClose(instrument('2330'));
    expect(transport.requests, [
      MarketDataGateway.twseUri,
      MarketDataGateway.tpexUri,
    ]);
    tpexDown = true;
    expect(await gateway(transport).listedNames(), hasLength(3));
  });

  test('no list had is no names', () async {
    final market = gateway(
      FakeTransport((_) async => const MarketResponse(500, '')),
    );
    expect(await market.listedNames(), isEmpty);
  });

  test('no trade, not listed and unsupported are told apart', () async {
    final market = gateway(
      FakeTransport((_) async => const MarketResponse(200, twseRows)),
    );
    expect(
      (await market.stockClose(instrument('2317'))).state,
      MarketState.missing,
    );
    expect(
      (await market.stockClose(instrument('9999'))).state,
      MarketState.missing,
    );
    // TWSE's day list leaves warrants out, so those of TPEx are too.
    for (final odd in [
      instrument('12345'),
      instrument('0050B1'),
      instrument('030001'),
      instrument('712345'),
      instrument('910322A'),
      instrument('01001'),
    ]) {
      expect(
        (await market.stockClose(odd)).state,
        MarketState.unsupported,
        reason: odd.symbol,
      );
    }
  });

  test('an old close is stale; a failed refresh keeps the last one', () async {
    var fail = false;
    final transport = FakeTransport(
      (_) async => fail
          ? const MarketResponse(503, '')
          : const MarketResponse(200, twseRows),
    );
    final market = gateway(transport);
    expect(
      (await market.stockClose(instrument('2330'))).state,
      MarketState.available,
    );

    // Within the cache time no new request is made.
    now = now.add(const Duration(minutes: 10));
    await market.stockClose(instrument('2330'));
    expect(transport.requests, hasLength(1));

    // Days later the refresh fails: the last close is kept, marked stale,
    // and the next attempt waits a minute.
    now = now.add(const Duration(days: 5));
    fail = true;
    final kept = await market.stockClose(instrument('2330'));
    expect(kept.state, MarketState.stale);
    expect(kept.value!.decimalPrice, '1234.50');
    await market.stockClose(instrument('2330'));
    expect(transport.requests, hasLength(2));

    // Once the provider answers again, the snapshot's date decides.
    fail = false;
    now = now.add(const Duration(minutes: 2));
    final old = await market.stockClose(instrument('2330'));
    expect(old.state, MarketState.stale);
    expect(transport.requests, hasLength(3));
  });

  test('a close dated after today is refused', () async {
    // Taipei's today is 2026-09-30; 9991231 is ROC 999, the year 2910.
    for (final date in ['1151001', '9991231']) {
      final market = gateway(
        FakeTransport(
          (_) async => MarketResponse(
            200,
            '[{"Date":"$date","Code":"2330","ClosingPrice":"1,234.50"}]',
          ),
        ),
      );
      final close = await market.stockClose(instrument('2330'));
      expect(close.state, MarketState.failed, reason: date);
      expect(close.value, isNull);
    }
    final today = gateway(
      FakeTransport(
        (_) async => const MarketResponse(
          200,
          '[{"Date":"1150930","Code":"2330","ClosingPrice":"1,234.50"}]',
        ),
      ),
    );
    expect(
      (await today.stockClose(instrument('2330'))).state,
      MarketState.available,
    );
  });

  test('a maintenance page sent with 200 does not replace the last good '
      'list: it stands in as stale, and the list is asked again a minute '
      'later, not after the cache time', () async {
    var body = twseRows;
    final transport = FakeTransport((_) async => MarketResponse(200, body));
    final market = gateway(transport);
    expect(
      (await market.stockClose(instrument('2330'))).state,
      MarketState.available,
    );
    now = now.add(const Duration(minutes: 21));
    body = '<html>系統維護中</html>';
    final kept = await market.stockClose(instrument('2330'));
    expect(kept.state, MarketState.stale);
    expect(kept.value!.decimalPrice, '1234.50');

    body = twseRows;
    now = now.add(const Duration(minutes: 2));
    expect(
      (await market.stockClose(instrument('2330'))).state,
      MarketState.available,
    );
    expect(transport.requests, hasLength(3));
  });

  test('a day list that never finishes fails at its deadline', () async {
    final market = MarketDataGateway(
      transport: FakeTransport((_) => Completer<MarketResponse>().future),
      clock: () => now,
      listDeadline: const Duration(milliseconds: 50),
    );
    expect(
      (await market.stockClose(instrument('2330'))).state,
      MarketState.failed,
    );
    expect((await market.rates()).state, MarketState.failed);
    expect(MarketDataGateway.defaultListDeadline, const Duration(minutes: 2));
  });

  test('concurrent lookups share one request', () async {
    final release = Completer<void>();
    final transport = FakeTransport((_) async {
      await release.future;
      return const MarketResponse(200, twseRows);
    });
    final market = gateway(transport);
    final both = Future.wait([
      market.stockClose(instrument('2330')),
      market.stockClose(instrument('0050')),
    ]);
    release.complete();
    final states = [for (final result in await both) result.state];
    expect(states, everyElement(MarketState.available));
    expect(transport.requests, hasLength(1));
  });

  test('a bad snapshot or a duplicated symbol fails closed', () async {
    for (final body in [
      '{"not":"a list"}',
      '[{"Date":"115","Code":"2330","ClosingPrice":"1"}]',
      '[{"Date":"1150929","Code":"2330","ClosingPrice":"1e3"}]',
      '[{"Date":"1150929","Code":"2330","ClosingPrice":"1"},'
          '{"Date":"1150929","Code":"2330","ClosingPrice":"2"}]',
    ]) {
      final market = gateway(
        FakeTransport((_) async => MarketResponse(200, body)),
      );
      expect(
        (await market.stockClose(instrument('2330'))).state,
        MarketState.failed,
        reason: body,
      );
    }
  });

  test('the JSON decoder is the one passed in, once per snapshot', () async {
    final decoded = <String>[];
    final market = MarketDataGateway(
      transport: FakeTransport(
        (_) async => const MarketResponse(200, twseRows),
      ),
      clock: () => now,
      decodeJson: (body) async {
        decoded.add(body);
        return jsonDecode(body);
      },
    );
    await market.stockClose(instrument('2330'));
    await market.stockClose(instrument('0050'));
    expect(decoded, [twseRows]);

    final broken = gateway(
      FakeTransport((_) async => const MarketResponse(200, '[{')),
    );
    expect(
      (await broken.stockClose(instrument('2330'))).state,
      MarketState.failed,
    );
  });

  group('a listed stock without a close today', () {
    String report(List<List<String>> rows) => jsonEncode({
      'stat': 'OK',
      'date': '20260901',
      'fields': [
        '日期',
        '成交股數',
        '成交金額',
        '開盤價',
        '最高價',
        '最低價',
        '收盤價',
        '漲跌價差',
        '成交筆數',
      ],
      'data': rows,
    });
    List<String> day(String date, String close, String change) => [
      date,
      '1,000',
      '30,000',
      close,
      close,
      close,
      close,
      change,
      '3',
    ];

    test('takes the last close in this month\'s report', () async {
      final transport = FakeTransport((uri) async {
        expect(uri.host, MarketDataGateway.twseHistoryHost);
        expect(uri.queryParameters['stockNo'], '2317');
        return MarketResponse(
          200,
          report([
            day('115/09/26', '201.50', '+1.50'),
            day('115/09/29', '--', ' 0.00'),
          ]),
        );
      });
      final result = await gateway(transport).listedHistoryClose('2317');
      expect(result.state, MarketState.available);
      expect(result.value!.decimalPrice, '201.50');
      expect(result.value!.decimalChange, '1.50');
      final asOf = result.value!.asOf;
      expect((asOf.year, asOf.month, asOf.day), (2026, 9, 26));
      expect(transport.requests.single.queryParameters['date'], '20260901');
    });

    test('goes back a month when this one has none yet', () async {
      now = DateTime.utc(2026, 10, 1, 1);
      final transport = FakeTransport((uri) async {
        final date = uri.queryParameters['date'];
        return MarketResponse(
          200,
          date == '20261001'
              ? jsonEncode({'stat': '很抱歉，沒有符合條件的資料!'})
              : report([day('115/09/30', '199.00', '-2.50')]),
        );
      });
      final result = await gateway(transport).listedHistoryClose('2317');
      expect(result.value!.decimalPrice, '199.00');
      expect(transport.requests.map((u) => u.queryParameters['date']), [
        '20261001',
        '20260901',
      ]);
    });

    test('goes back a month when this one\'s report cannot be had', () async {
      final transport = FakeTransport(
        (uri) async => uri.queryParameters['date'] == '20260901'
            ? const MarketResponse(503, '')
            : MarketResponse(
                200,
                report([day('115/08/31', '198.00', '-2.50')]),
              ),
      );
      final result = await gateway(transport).listedHistoryClose('2317');
      expect(result.value!.decimalPrice, '198.00');
      expect(transport.requests.last.queryParameters['date'], '20260801');
      // Neither month: as the last of them failed.
      final down = FakeTransport((_) async => const MarketResponse(503, ''));
      expect(
        (await gateway(down).listedHistoryClose('2317')).state,
        MarketState.failed,
      );
      expect(down.requests.map((u) => u.queryParameters['date']).toSet(), {
        '20260901',
        '20260801',
      });
    });

    test('a day after today in the report is passed over', () async {
      final transport = FakeTransport(
        (_) async => MarketResponse(
          200,
          report([
            day('115/09/26', '201.50', '+1.50'),
            day('115/10/02', '999.00', '+1.00'),
          ]),
        ),
      );
      final market = gateway(transport);
      final result = await market.listedHistoryClose('2317');
      expect(result.value!.decimalPrice, '201.50');
      final month = await market.monthCloses('2317', 2026, 9);
      expect([for (final c in month.value!) c.decimalPrice], ['201.50']);
    });

    test('a page that is not a report fails closed', () async {
      final transport = FakeTransport(
        (_) async => const MarketResponse(200, '{"stat":"OK","data":[]}'),
      );
      final result = await gateway(transport).listedHistoryClose('2317');
      expect(result.state, MarketState.failed);
      expect(
        (await gateway(transport).listedHistoryClose('AAPL')).state,
        MarketState.unsupported,
      );
    });
  });

  test(
    'a day list out of reach is told apart from a stock not on it',
    () async {
      final down = gateway(
        FakeTransport((_) async => throw const FormatException('offline')),
      );
      final unreached = await down.stockClose(instrument('2330'));
      expect(
        (unreached.state, unreached.unreached),
        (MarketState.failed, true),
      );
      final up = gateway(
        FakeTransport((_) async => const MarketResponse(200, '[]')),
      );
      final missing = await up.stockClose(instrument('2330'));
      expect((missing.state, missing.unreached), (MarketState.missing, false));
    },
  );

  group('month reports', () {
    const busy = '{"stat":"很抱歉，目前線上人數過多，請您稍候再試"}';

    test('a busy reply fails; it is not a month with no trade', () async {
      final transport = FakeTransport(
        (_) async => const MarketResponse(200, busy),
      );
      final market = gateway(transport);
      expect(
        (await market.monthCloses('2317', 2026, 8)).state,
        MarketState.failed,
      );
      // Not kept as a report for 20 minutes: asked again at once.
      await market.monthCloses('2317', 2026, 8);
      expect(transport.requests, hasLength(2));
      now = now.add(const Duration(minutes: 2));
      expect(
        (await market.listedHistoryClose('2330')).state,
        MarketState.failed,
      );
    });

    test('TWSE\'s "no data" is a month with no trade', () async {
      final transport = FakeTransport(
        (_) async => const MarketResponse(
          200,
          '{"stat":"${MarketDataGateway.twseNoData}"}',
        ),
      );
      final month = await gateway(transport).monthCloses('2317', 2026, 8);
      expect(month.state, MarketState.missing);
      expect(month.value, isEmpty);
    });

    test('requests to one exchange go one at a time, a gap apart; other '
        'hosts and the day lists are not held up', () async {
      final events = <String>[];
      final transport = FakeTransport((uri) async {
        events.add('get ${uri.host} ${uri.queryParameters['date'] ?? ''}');
        return const MarketResponse(200, busy);
      });
      final market = MarketDataGateway(
        transport: transport,
        clock: () => now,
        pause: (gap) async {
          events.add('pause ${gap.inSeconds}s');
        },
      );
      await Future.wait([
        market.monthCloses('2317', 2026, 6),
        market.monthCloses('2317', 2026, 7),
        market.monthCloses('6488', 2026, 7, otc: true),
      ]);
      final twse = [
        for (final e in events)
          if (e.contains(MarketDataGateway.twseHistoryHost) ||
              e.startsWith('pause'))
            e,
      ];
      // The second TWSE request waits out the 2 s after the first.
      expect(
        twse.indexOf('get www.twse.com.tw 20260701'),
        greaterThan(twse.indexOf('pause 2s')),
      );
      expect(
        MarketDataGateway.defaultMonthReportGap,
        const Duration(seconds: 2),
      );
      expect(events.where((e) => e.startsWith('get')), hasLength(3));
    });

    test('a slow reply holds the next request to that exchange until it '
        'is in', () async {
      final events = <String>[];
      final first = Completer<void>();
      final transport = FakeTransport((uri) async {
        final date = uri.queryParameters['date'] ?? '';
        events.add('get $date');
        if (date == '20260601') await first.future;
        events.add('reply $date');
        return const MarketResponse(200, busy);
      });
      final market = MarketDataGateway(
        transport: transport,
        clock: () => now,
        pause: (gap) async => events.add('pause'),
      );
      final both = Future.wait([
        market.monthCloses('2317', 2026, 6),
        market.monthCloses('2317', 2026, 7),
      ]);
      await pumpEventQueue();
      expect(events, ['get 20260601'], reason: 'the second went out early');
      first.complete();
      await both;
      expect(events, [
        'get 20260601',
        'reply 20260601',
        'pause',
        'get 20260701',
        'reply 20260701',
        // The gap the next request would wait out.
        'pause',
      ]);
    });
  });
}
