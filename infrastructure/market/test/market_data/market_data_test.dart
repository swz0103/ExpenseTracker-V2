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

/// The shape of Bank of Taiwan's board: buy side, then sell side, each
/// with cash, spot and seven forward columns.
String board(List<String> rows) {
  final days = [10, 30, 60, 90, 120, 150, 180];
  final side = ['匯率', '現金', '即期', for (final d in days) '遠期$d天'];
  final header = ['\uFEFF幣別', ...side, ...side].join(',');
  return [header, ...rows].join('\r\n');
}

String boardRow(String code, String cashBuy, String spotBuy, String spotSell) {
  final forwards = List.filled(7, '0.00000').join(',');
  final buy = ['本行買入', cashBuy, spotBuy, forwards];
  final sell = ['本行賣出', '32.15500', spotSell, forwards];
  return [code, ...buy, ...sell].join(',');
}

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
    for (final odd in [instrument('12345'), instrument('0050B1')]) {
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

  test('a close dated after today is refused (D95)', () async {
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

  test('a maintenance page in place of the bank board keeps the last '
      'board, stale', () async {
    var body = board([boardRow('USD', '31.48500', '31.83500', '31.98500')]);
    final market = gateway(
      FakeTransport((_) async => MarketResponse(200, body)),
    );
    expect((await market.bankRates()).state, MarketState.available);
    now = now.add(const Duration(minutes: 21));
    body = '<html>maintenance</html>';
    final kept = await market.bankRates();
    expect(kept.state, MarketState.stale);
    // Told apart from no connection, so the app can note it.
    expect(kept.reason, 'Bad board');
    expect(kept.value![Currency.of('USD')], isNotNull);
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
    expect((await market.bankRates()).state, MarketState.failed);
    expect(MarketDataGateway.defaultListDeadline, const Duration(minutes: 2));
  });

  test('the board is dated by the day the bank posted it, not the day it '
      'was fetched', () async {
    // Monday 5 October in Taipei; the board was posted Friday 16:00.
    now = DateTime.utc(2026, 10, 5, 1);
    final rows = board([boardRow('USD', '31.48500', '31.83500', '31.98500')]);
    Future<BusinessDate> dated(DateTime? postedAt) async {
      final market = gateway(
        FakeTransport(
          (_) async => MarketResponse(200, rows, postedAt: postedAt),
        ),
      );
      return (await market.bankRates()).value!.asOf;
    }

    expect(
      await dated(DateTime.utc(2026, 10, 2, 8)),
      BusinessDate(2026, 10, 2),
    );
    // No posting time: the day it was fetched, as before.
    expect(await dated(null), BusinessDate(2026, 10, 5));
    // A posting time after today is not taken (D95).
    expect(
      await dated(DateTime.utc(2026, 10, 9, 8)),
      BusinessDate(2026, 10, 5),
    );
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

  test('the bank board gives exact rates for the currencies used', () async {
    now = DateTime.utc(2026, 9, 30, 17); // 01:00 on 1 October in Taipei.
    final transport = FakeTransport(
      (_) async => MarketResponse(
        200,
        board([
          boardRow('USD', '31.48500', '31.83500', '31.98500'),
          boardRow('JPY', '0.20570', '0.21250', '0.21750'),
          boardRow('THB', '0.00000', '0.95870', '1.00870'),
          boardRow('ZAR', '0.00000', '1.77000', '1.85000'),
        ]),
      ),
    );
    final result = await gateway(transport).bankRates();
    expect(result.state, MarketState.available);
    final rates = result.value!;
    expect(rates.asOf, BusinessDate(2026, 10, 1));
    final usd = rates[Currency.of('USD')]!;
    final hundred = Money(Currency.of('USD'), BigInt.from(10000));
    // Valued at the spot buying rate; whole NT$, rounded half up.
    expect(
      usd.rateFor(BoardSide.buying)!.convert(hundred).minorUnits,
      BigInt.from(3184),
    );
    // What is owed in US\$ at the spot selling rate (D59).
    expect(
      usd.rateFor(BoardSide.selling)!.convert(hundred).minorUnits,
      BigInt.from(3199),
    );
    expect(rates[Currency.of('THB')]!.cashBuy, isNull);
    expect(rates[Currency.of('THB')]!.rateFor(BoardSide.buying), isNotNull);
    expect(rates[Currency.of('THB')]!.rateFor(BoardSide.selling), isNotNull);
    // A currency this app does not use is skipped.
    expect(rates.rates.keys, {'USD', 'JPY', 'THB'});
  });

  test('a page that is not the board, or fails, is refused', () async {
    for (final response in [
      const MarketResponse(200, '<html>maintenance</html>'),
      MarketResponse(200, board(['USD,本行買入,31.4,31.8'])),
      const MarketResponse(500, ''),
    ]) {
      final market = gateway(FakeTransport((_) async => response));
      final result = await market.bankRates();
      expect(result.state, MarketState.failed, reason: response.body);
      expect(
        result.reason,
        response.statusCode == 200 ? 'Bad board' : 'Request failed',
        reason: response.body,
      );
    }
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

    test('a day after today in the report is passed over (D95)', () async {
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

  test('a day list out of reach is told apart from a stock not on it '
      '(review 52 #5)', () async {
    final down = gateway(
      FakeTransport((_) async => throw const FormatException('offline')),
    );
    final unreached = await down.stockClose(instrument('2330'));
    expect((unreached.state, unreached.unreached), (MarketState.failed, true));
    final up = gateway(
      FakeTransport((_) async => const MarketResponse(200, '[]')),
    );
    final missing = await up.stockClose(instrument('2330'));
    expect((missing.state, missing.unreached), (MarketState.missing, false));
  });

  group('month reports (review 52)', () {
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
        'is in (review 61 5)', () async {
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
