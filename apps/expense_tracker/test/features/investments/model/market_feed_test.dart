/// Checks the closing prices and rates fetched for a ledger: the prices
/// reach the holdings, a stock the exchanges do not quote is named, a
/// stock bought without a close is fetched at once, and a holding's daily
/// closes are read month by month, the finished months kept on the phone.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/features/investments/model/market_feed.dart';
import 'package:expense_tracker/src/features/investments/model/price_months.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

final _now = DateTime.utc(2026, 9, 30, 4);

const _twse = '''[
  {"Date":"1150929","Code":"2330","Name":"台積電","ClosingPrice":"1,234.50"}
]''';

/// A month report with a close on each of [days] (ROC dates).
String _report(List<(String, String)> days) => jsonEncode({
  'stat': 'OK',
  'fields': ['日期', '收盤價'],
  'data': [
    for (final (day, close) in days) [day, close],
  ],
});

/// The exchanges as the tests need them: 2330 on TWSE, with closes in
/// August and September; 6488 over the counter, on TPEx only; anything
/// else unknown. [failing] codes have their month reports refused.
final class _Exchanges implements MarketTransport {
  _Exchanges({this.failing = const {}});

  final Set<String> failing;

  /// While set, TWSE answers August with its "too many users" reply.
  var busyAugust = false;
  final asked = <Uri>[];

  int get twseMonths =>
      asked.where((u) => u.host == MarketDataGateway.twseHistoryHost).length;
  int get tpexMonths => asked.where((u) => u.host == 'www.tpex.org.tw').length;

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked.add(uri);
    if (uri == MarketDataGateway.twseUri) return MarketResponse(200, _twse);
    if (uri.host == MarketDataGateway.twseHistoryHost) {
      final code = uri.queryParameters['stockNo'];
      final date = uri.queryParameters['date'];
      if (failing.contains(code)) return const MarketResponse(500, '');
      if (busyAugust && date == '20260801') {
        return MarketResponse(200, jsonEncode({'stat': '很抱歉，目前線上人數過多，請您稍候再試'}));
      }
      if (code != '2330') {
        return MarketResponse(200, jsonEncode({'stat': '沒有符合條件的資料'}));
      }
      return MarketResponse(
        200,
        date == '20260801'
            ? _report([('115/08/28', '1,100.00'), ('115/08/31', '1,110.00')])
            : _report([('115/09/29', '1,234.50')]),
      );
    }
    if (uri.host == 'www.tpex.org.tw' &&
        uri.queryParameters['code'] == '6488') {
      final september = uri.queryParameters['date'] == '2026/09/01';
      return MarketResponse(
        200,
        jsonEncode({
          'stat': 'ok',
          'tables': [
            {
              'fields': ['日期', '收盤'],
              'data': [
                if (september) ['115/09/15', '520.00'],
              ],
            },
          ],
        }),
      );
    }
    // TPEx's day list answers, with none of the codes asked.
    if (uri == MarketDataGateway.tpexUri) {
      return const MarketResponse(200, '[]');
    }
    return const MarketResponse(404, '');
  }
}

/// TWSE for a chart back five years: every month of 2330 has a
/// close on its 10th, and each year report a figure for every month.
final class _FiveYears implements MarketTransport {
  final asked = <Uri>[];

  /// Time passed, as the gateway's pauses between requests add it up.
  var elapsed = Duration.zero;

  /// When each request was sent.
  final sentAt = <Duration>[];

  int get yearReports => asked.where((u) => u.path.contains('FMSRFK')).length;

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked.add(uri);
    sentAt.add(elapsed);
    if (uri == MarketDataGateway.twseUri) return MarketResponse(200, _twse);
    final date = uri.queryParameters['date']!;
    final year = int.parse(date.substring(0, 4));
    final roc = year - 1911;
    if (uri.path.contains('FMSRFK')) {
      return MarketResponse(
        200,
        jsonEncode({
          'stat': 'OK',
          'fields': ['年度', '月份', '最高價', '最低價', '加權(A/B)平均價'],
          'data': [
            for (var m = 1; m <= 12; m++) [roc, m, '1.00', '1.00', '$m.50'],
          ],
        }),
      );
    }
    final month = date.substring(4, 6);
    return MarketResponse(
      200,
      _report([('$roc/$month/10', '${int.parse(month)}.00')]),
    );
  }
}

/// [inner] for a stock listed in 2024: before it, neither exchange has
/// any report of it.
final class _Listed2024 implements MarketTransport {
  final inner = _FiveYears();

  List<Uri> get asked => inner.asked;

  @override
  Future<MarketResponse> get(Uri uri) async {
    final date = uri.queryParameters['date'];
    if (date != null &&
        uri.host == MarketDataGateway.twseHistoryHost &&
        int.parse(date.substring(0, 4)) < 2024) {
      inner.asked.add(uri);
      return MarketResponse(200, jsonEncode({'stat': '很抱歉，沒有符合條件的資料!'}));
    }
    if (date != null && uri.host == 'www.tpex.org.tw') {
      inner.asked.add(uri);
      return MarketResponse(
        200,
        jsonEncode({
          'stat': 'ok',
          'tables': [
            {
              'fields': ['日期', '收盤'],
              'data': [],
            },
          ],
        }),
      );
    }
    return inner.get(uri);
  }
}

/// A stock that moved from 上櫃 to 上市 in 2024: TWSE has it from then on
/// (its month and year reports), TPEx has a close on the 10th of every
/// month before; with [tpexDown], TPEx fails instead.
final class _MovedIn2024 implements MarketTransport {
  final inner = _FiveYears();
  var tpexDown = false;

  List<Uri> get asked => inner.asked;

  @override
  Future<MarketResponse> get(Uri uri) async {
    final date = uri.queryParameters['date'];
    if (date != null &&
        uri.host == MarketDataGateway.twseHistoryHost &&
        int.parse(date.substring(0, 4)) < 2024) {
      inner.asked.add(uri);
      return MarketResponse(200, jsonEncode({'stat': '很抱歉，沒有符合條件的資料!'}));
    }
    if (date != null && uri.host == 'www.tpex.org.tw') {
      inner.asked.add(uri);
      if (tpexDown) return const MarketResponse(500, '');
      final year = int.parse(date.substring(0, 4));
      final month = date.substring(5, 7);
      return MarketResponse(
        200,
        jsonEncode({
          'stat': 'ok',
          'tables': [
            {
              'fields': ['日期', '收盤'],
              'data': [
                if (year < 2024) ['${year - 1911}/$month/10', '$month.00'],
              ],
            },
          ],
        }),
      );
    }
    return inner.get(uri);
  }
}

/// [inner], with every TWSE year report refused.
final class _YearRefused implements MarketTransport {
  _YearRefused(this.inner);

  final _FiveYears inner;
  var refused = 0;

  @override
  Future<MarketResponse> get(Uri uri) async {
    if (uri.path.contains('FMSRFK')) {
      refused++;
      inner.asked.add(uri);
      return const MarketResponse(500, '');
    }
    return inner.get(uri);
  }
}

/// [inner], refusing every month or year report after the first [after].
final class _Refusing implements MarketTransport {
  _Refusing(this.inner, this.after);

  final MarketTransport inner;
  final int after;
  var _sent = 0;

  @override
  Future<MarketResponse> get(Uri uri) async {
    if (uri.host == MarketDataGateway.twseHistoryHost && _sent++ >= after) {
      return const MarketResponse(500, '');
    }
    return inner.get(uri);
  }
}

Entry buy(Ledger ledger, String code) => Entry(
  id: ledger.newId(),
  date: DateTime.utc(2026, 9, 1),
  type: EntryType.buy,
  amount: 10000,
  account: 'broker',
  holding: code,
  shares: 10,
);

void main() {
  late Directory directory;
  late FileBox box;
  setUp(() async {
    directory = Directory.systemTemp.createTempSync('feed-');
    final keys = await KeyringCodec(kdf: PasswordKdf.insecureForTests)
        .create('feed password');
    box = await FileBox.derive(keys.unlocked, FileBox.prices);
  });
  tearDown(() => directory.deleteSync(recursive: true));

  /// The ledger's directory the months are kept in.
  Directory ledgerDir() => Directory('${directory.path}/ledger');

  /// The months kept, sealed with the test's key, read afresh.
  Future<Map<String, CodeMonths>> keptMonths() =>
      PriceMonths(ledgerDir(), seal: box.seal, open: box.open).read();

  /// A ledger of its own on [exchanges], with a brokerage account that
  /// bought [held], and the feed for it keeping months in [kept]. The
  /// gateway's pause between month reports is over at once unless
  /// [pause] is given: the real two seconds (`defaultMonthReportGap`)
  /// only made each test wait; a test of the pacing
  /// passes its own and counts the gaps asked for.
  Future<(Ledger, MarketFeed)> open(
    MarketTransport exchanges, {
    bool kept = false,
    bool gateway = true,
    List<String> held = const [],
    bool letGo = true,
    bool foreign = false,
    Future<void> Function(Duration gap) pause = _noPause,
    void Function(SqlLedgerDataSource source)? opened,
  }) async {
    final vault = LedgerVault(
      directory.createTempSync('book-'),
      codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
    );
    final (store, _) = await vault.create('feed password');
    addTearDown(store.close);
    final dataSource = SqlLedgerDataSource(
      store.store,
      clock: FixedClock(UtcInstant(_now)),
      market: gateway
          ? MarketDataGateway(
              transport: exchanges,
              clock: () => _now,
              pause: pause,
            )
          : null,
    );
    opened?.call(dataSource);
    final ledger = await dataSource.load();
    ledger.accountCommands.addAccount(
      const Account('broker', '證券戶', AccountKind.bank, 500000),
    );
    if (foreign) {
      ledger.accountCommands.addAccount(
        const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      );
    }
    for (final code in held) {
      ledger.entryCommands.add(buy(ledger, code));
    }
    final feed = MarketFeed(
      dataSource,
      changes: ledger,
      holdings: ledger.holdings,
      commands: ledger.holdingCommands,
      today: () => ledger.today,
      ratesWanted: () => ledger.accounts.all.any((a) => a.foreign),
      clock: () => _now,
      kept: kept
          ? PriceMonths(ledgerDir(), seal: box.seal, open: box.open)
          : null,
    );
    if (letGo) addTearDown(feed.dispose);
    return (ledger, feed);
  }

  test('a refresh puts the closing price on the holding', () async {
    final (ledger, feed) = await open(_Exchanges(), held: ['2330']);
    expect(ledger.holding('2330')!.price, 1000);
    await feed.refresh(force: true);
    expect(ledger.holding('2330')!.price, 1234.5);
    expect(ledger.holding('2330')!.value, 12345);
    expect(feed.problem, isNull);
    expect(feed.busy, isFalse);
  });

  test('the names of the listed stocks come from the lists its closes do; '
      'none with no source', () async {
    final (_, feed) = await open(_Exchanges());
    expect(await feed.listedNames(), {'2330': '台積電'});
    final (_, none) = await open(_Exchanges(), gateway: false);
    expect(await none.listedNames(), isEmpty);
  });

  test('a stock the exchanges do not quote is named', () async {
    final (_, feed) = await open(_Exchanges(), held: ['2330', '9999']);
    await feed.refresh(force: true);
    expect(feed.problem, '9999 抓不到收盤價');
  });

  test('an ETF quoted in a foreign currency is not asked for, as its price is '
      'no NT\$: it stands at its cost, and is no problem', () async {
    final exchanges = _Exchanges();
    final (ledger, feed) = await open(exchanges, held: ['00668K']);
    await feed.refresh(force: true);
    expect(exchanges.asked, isEmpty);
    expect(feed.problem, isNull);
    expect(ledger.holdings.hasQuote('00668K'), isFalse);
    // Bought for 10,000.
    expect(ledger.holding('00668K')!.value, 10000);
    expect(await feed.history('00668K', DateTime.utc(2026, 8)), isEmpty);
    expect(exchanges.asked, isEmpty);
    // A price in NT\$ typed by hand stands.
    await feed.typeClose('00668K', 1100);
    expect(ledger.holding('00668K')!.value, 11000);
  });

  test('a refresh within twenty minutes of the last is not made', () async {
    final exchanges = _Exchanges();
    final (_, feed) = await open(exchanges);
    await feed.refresh();
    final asked = exchanges.asked.length;
    await feed.refresh();
    expect(exchanges.asked, hasLength(asked));
  });

  test('a stock bought without a close is fetched at once', () async {
    final (ledger, _) = await open(_Exchanges());
    expect(ledger.holdings.hasQuote('2330'), isFalse);
    ledger.entryCommands.add(buy(ledger, '2330'));
    await pumpEventQueue();
    expect(ledger.holding('2330')!.price, 1234.5);
  });

  group('the exchange rates', () {
    bool askedRates(_Exchanges exchanges) =>
        exchanges.asked.contains(MarketDataGateway.ratesUri);

    test('are not asked without an account in another currency', () async {
      final exchanges = _Exchanges();
      final (_, feed) = await open(exchanges, held: ['2330']);
      await feed.refresh(force: true);
      expect(exchanges.asked, contains(MarketDataGateway.twseUri));
      expect(askedRates(exchanges), isFalse);
    });

    test('nor is anything asked without shares or such an account', () async {
      final exchanges = _Exchanges();
      final (_, feed) = await open(exchanges);
      await feed.refresh(force: true);
      expect(exchanges.asked, isEmpty);
    });

    test('are asked while an account is kept in another currency', () async {
      final exchanges = _Exchanges();
      final (_, feed) = await open(exchanges, foreign: true);
      await feed.refresh(force: true);
      expect(askedRates(exchanges), isTrue);
    });

    test('are asked at once when the first such account is kept', () async {
      final exchanges = _Exchanges();
      final (ledger, feed) = await open(exchanges);
      await feed.refresh(force: true);
      expect(askedRates(exchanges), isFalse);
      ledger.accountCommands.addAccount(
        const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      );
      await pumpEventQueue();
      expect(askedRates(exchanges), isTrue);
      // Asked once: another change does not ask them again.
      exchanges.asked.clear();
      ledger.accountCommands.addAccount(
        const Account('jpy', '日圓', AccountKind.bank, 0, currency: 'JPY'),
      );
      await pumpEventQueue();
      expect(askedRates(exchanges), isFalse);
    });

    test('are asked once a fetch under way when the '
        'first such account is kept ends', () async {
      final exchanges = _Held(_Exchanges());
      final (ledger, feed) = await open(exchanges, held: ['2330']);
      // Under way: the ledger had no account in another currency yet.
      final first = feed.refresh(force: true);
      await pumpEventQueue();
      expect(feed.busy, isTrue);
      ledger.accountCommands.addAccount(
        const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      );
      await pumpEventQueue();
      exchanges.release();
      await first;
      await pumpEventQueue();
      expect(exchanges.inner.asked, contains(MarketDataGateway.ratesUri));
      // The next fetch is in the gap: without the look after the first,
      // the rates would wait for it.
      exchanges.inner.asked.clear();
      await feed.refresh();
      expect(exchanges.inner.asked, isEmpty);
    });

    test('a rate doubted is no longer told once no '
        'account is in another currency', () async {
      late SqlLedgerDataSource source;
      final exchanges = _Exchanges();
      final (ledger, feed) = await open(
        exchanges,
        held: ['2330'],
        foreign: true,
        opened: (j) => source = j,
      );
      await feed.refresh(force: true);
      source.doubtfulRates = const ['USD'];
      await feed.refresh(force: true);
      expect(feed.problem, contains('USD'));
      ledger.accountCommands.removeAccount('usd');
      await feed.refresh(force: true);
      expect(feed.problem, isNot(contains('USD')));
    });
  });

  test('once let go, the feed no longer follows the ledger', () async {
    final exchanges = _Exchanges();
    final (ledger, feed) = await open(exchanges, letGo: false);
    feed.dispose();
    ledger.entryCommands.add(buy(ledger, '2330'));
    await pumpEventQueue();
    expect(exchanges.asked, isEmpty);
    expect(ledger.holdings.hasQuote('2330'), isFalse);
  });

  group('a holding\'s daily closes', () {
    test('run from the month asked to today, oldest first', () async {
      final (_, feed) = await open(_Exchanges());
      final closes = await feed.history('2330', DateTime.utc(2026, 8, 15));
      expect(closes, [
        (DateTime.utc(2026, 8, 28), 1100.0),
        (DateTime.utc(2026, 8, 31), 1110.0),
        (DateTime.utc(2026, 9, 29), 1234.5),
      ]);
    });

    test('fill the past days the dated table lacks, once a close is '
        'kept', () async {
      final (ledger, feed) = await open(_Exchanges(), held: ['2330']);
      // Nothing kept yet: the month's closes fill no day.
      await feed.history('2330', DateTime.utc(2026, 8));
      expect(ledger.marketData.history.closes.isEmpty, isTrue);
      await feed.refresh(force: true);
      expect(
        ledger.marketData.history.closes.latestOf('2330'),
        BusinessDate(2026, 9, 29),
      );
      await feed.history('2330', DateTime.utc(2026, 8));
      final market = ledger.marketData;
      // 8/28 and 8/31 now kept, as fetched on 9/30; 9/29 is the
      // daily fetch's, left as it was.
      expect(
        market.history.closes.exactly('2330', BusinessDate(2026, 8, 28)),
        1100,
      );
      expect(market.closeOn('2330', DateTime.utc(2026, 9, 1)), (
        figure: 1110.0,
        of: BusinessDate(2026, 8, 31),
        found: FoundOn.earlierDay,
      ));
      expect(
        market.history.closeFetchedOn('2330', BusinessDate(2026, 8, 31)),
        BusinessDate(2026, 9, 30),
      );
      expect(
        market.history.closes.exactly('2330', BusinessDate(2026, 9, 29)),
        1234.5,
      );
    });

    test('of a finished month are kept on the phone, sealed, and not '
        'asked again', () async {
      final first = _Exchanges();
      final (_, feed) = await open(first, kept: true);
      await feed.history('2330', DateTime.utc(2026, 8));
      expect(first.twseMonths, 2);
      final months = await keptMonths();
      expect(months.keys, ['2330']);
      expect(months['2330']!.otc, isFalse);
      expect(months['2330']!.months.keys, ['2026-08']);
      // Neither the code nor the months are in the clear:
      // one sealed file, no file named by the code.
      final names = [
        for (final f in ledgerDir().listSync()) f.uri.pathSegments.last,
      ];
      expect(names, contains(PriceMonths.name));
      expect(names.where((n) => n.contains('2330')), isEmpty);
      final bytes = File('${ledgerDir().path}/${PriceMonths.name}')
          .readAsBytesSync();
      expect(latin1.decode(bytes).contains('2330'), isFalse);

      // Opened again: only this month, which is still going, is asked.
      final again = _Exchanges();
      final (_, later) = await open(again, kept: true);
      final closes = await later.history('2330', DateTime.utc(2026, 8));
      expect(again.twseMonths, 1);
      // Days read back from the phone are UTC midnight, as fetched ones
      // are, so a buy's day and the span's first day match them.
      expect(closes, [
        (DateTime.utc(2026, 8, 28), 1100.0),
        (DateTime.utc(2026, 8, 31), 1110.0),
        (DateTime.utc(2026, 9, 29), 1234.5),
      ]);
    });

    test('of a stock traded over the counter come from TPEx, asked there '
        'first once known', () async {
      final first = _Exchanges();
      final (_, feed) = await open(first, kept: true);
      final closes = await feed.history('6488', DateTime.utc(2026, 8));
      expect(closes, [(DateTime.utc(2026, 9, 15), 520.0)]);
      final kept = (await keptMonths())['6488']!;
      expect(kept.otc, isTrue);
      // August, when it traded nowhere, is kept as a month with no closes.
      expect(kept.months, {'2026-08': <(DateTime, double)>[]});

      final again = _Exchanges();
      final (_, later) = await open(again, kept: true);
      await later.history('6488', DateTime.utc(2026, 9));
      expect(again.twseMonths, 0);
      expect(again.tpexMonths, 1);
    });

    test('of a month that cannot be read are left out, not kept', () async {
      final (_, feed) = await open(_Exchanges(failing: {'2330'}), kept: true);
      expect(await feed.history('2330', DateTime.utc(2026, 8)), isEmpty);
      expect(
        File('${ledgerDir().path}/${PriceMonths.name}').existsSync(),
        isFalse,
      );
    });

    test('kept in a file that cannot be read are fetched again', () async {
      final file = File('${ledgerDir().path}/${PriceMonths.name}');
      file.parent.createSync();
      file.writeAsStringSync('junk');
      final exchanges = _Exchanges();
      final (_, feed) = await open(exchanges, kept: true);
      final closes = await feed.history('2330', DateTime.utc(2026, 8));
      expect(exchanges.twseMonths, 2);
      expect(closes, hasLength(3));
    });

    test('a busy reply is not kept as an empty month; the month is asked '
        'again and kept once read', () async {
      final exchanges = _Exchanges()..busyAugust = true;
      final (_, feed) = await open(exchanges, kept: true);
      final first = await feed.history('2330', DateTime.utc(2026, 8));
      // September read; August refused, so the run stops there.
      expect(first, [(DateTime.utc(2026, 9, 29), 1234.5)]);
      expect((await keptMonths())['2330']?.months ?? const {}, isEmpty);
      exchanges.busyAugust = false;
      final again = await feed.history('2330', DateTime.utc(2026, 8));
      expect(again, hasLength(3));
      expect((await keptMonths())['2330']!.months['2026-08'], hasLength(2));
    });

    test(
      'an empty month an older version kept is asked again once a run',
      () async {
        final exchanges = _Exchanges();
        await PriceMonths(ledgerDir(), seal: box.seal, open: box.open).write({
          '2330': (
            otc: false,
            months: {'2026-08': <(DateTime, double)>[]},
            figures: const {},
            noTrade: const {},
          ),
        });
        final (_, feed) = await open(exchanges, kept: true);
        expect(await feed.history('2330', DateTime.utc(2026, 8)), hasLength(3));
        expect((await keptMonths())['2330']!.months['2026-08'], hasLength(2));
      },
    );

    test('a chart back five years asks one month at a time, paced, newest '
        'first, and stops at the first refusal', () async {
      final exchanges = _Exchanges(failing: {'2330'});
      final gaps = <Duration>[];
      final (_, feed) = await open(
        exchanges,
        kept: true,
        pause: (gap) async => gaps.add(gap),
      );
      expect(await feed.history('2330', DateTime.utc(2021, 10)), isEmpty);
      // September refused: one request, not sixty.
      expect(exchanges.twseMonths, 1);

      final healthy = _Exchanges();
      final (_, later) = await open(
        healthy,
        kept: true,
        pause: (gap) async => gaps.add(gap),
      );
      await later.history('2330', DateTime.utc(2026, 8));
      final months = [
        for (final u in healthy.asked)
          if (u.host == MarketDataGateway.twseHistoryHost)
            u.queryParameters['date'],
      ];
      expect(months, ['20260901', '20260801']);
      expect(gaps, everyElement(MarketDataGateway.defaultMonthReportGap));
      expect(gaps, isNotEmpty);
    });

    test('a chart back five years is drawn whole within twenty '
        'seconds: kept first, three months by day, then a year report a '
        'year; the older days follow', () async {
      final exchanges = _FiveYears();
      final (_, chart) = await open(
        exchanges,
        kept: true,
        pause: (gap) async => exchanges.elapsed += gap,
      );
      final from = DateTime.utc(2021, 10);
      // Each line drawn, with the requests sent by then.
      final drawn = <(int, List<(DateTime, double)>)>[];
      final closes = await chart.history(
        '2330',
        from,
        onPartial: (line) => drawn.add((exchanges.asked.length, line)),
      );
      // Nothing kept: the first line drawn is empty, before any request.
      expect(drawn.first.$1, 0);
      expect(drawn.first.$2, isEmpty);
      final whole = drawn.firstWhere(
        (d) =>
            {for (final (day, _) in d.$2) (day.year, day.month)}.length == 60,
      );
      // Three months by day, then 2026, 2025 ... 2021: nine requests,
      // the last sent 16 s in.
      expect(whole.$1, 3 + 6);
      expect(exchanges.yearReports, 6);
      expect(exchanges.sentAt[whole.$1 - 1], const Duration(seconds: 16));
      expect(
        exchanges.sentAt[whole.$1 - 1],
        lessThan(const Duration(seconds: 20)),
      );
      // Newest first throughout.
      final days = [
        for (final u in exchanges.asked)
          if (!u.path.contains('FMSRFK')) u.queryParameters['date'],
      ];
      expect(days.take(4), ['20260901', '20260801', '20260701', '20260601']);
      final years = [
        for (final u in exchanges.asked)
          if (u.path.contains('FMSRFK')) u.queryParameters['date'],
      ];
      expect(years, [
        '20260101',
        '20250101',
        '20240101',
        '20230101',
        '20220101',
        '20210101',
      ]);
      // The older days followed, each replacing its month's figure: the
      // line ends as one close a month, on the 10th.
      expect(closes, hasLength(60));
      expect(closes.every((c) => c.$1.day == 10), isTrue);
      expect(exchanges.asked, hasLength(3 + 6 + 57));
      // Kept: opened again, all but this month is drawn at once, and
      // only this month is asked.
      final again = _FiveYears();
      final (_, reopened) = await open(again, kept: true);
      final first = <List<(DateTime, double)>>[];
      await reopened.history('2330', from, onPartial: first.add);
      expect(first.first, hasLength(59));
      expect(again.asked, hasLength(1));
    });

    test('a refused year report stops the run', () async {
      final exchanges = _FiveYears();
      final refusing = _YearRefused(exchanges);
      final (_, chart) = await open(refusing, kept: true);
      await chart.history('2330', DateTime.utc(2021, 10));
      // The three newest months by day, then the one year report refused.
      expect(refusing.refused, 1);
      expect(exchanges.asked, hasLength(3 + 1));
    });

    test('a year with no trade is not asked again next run', () async {
      // Listed in 2024: 2021 to 2023 have no year report and no month's.
      final exchanges = _Listed2024();
      List<String?> years() => [
        for (final u in exchanges.asked)
          if (u.path.contains('FMSRFK')) u.queryParameters['date'],
      ];
      // Three months by day and six year reports, then refusals.
      final (_, chart) = await open(_Refusing(exchanges, 9), kept: true);
      await chart.history('2330', DateTime.utc(2021, 10));
      expect(years(), hasLength(6));
      exchanges.asked.clear();
      final (_, again) = await open(_Refusing(exchanges, 9), kept: true);
      await again.history('2330', DateTime.utc(2021, 10));
      expect(years(), isEmpty);
      expect(
        (await keptMonths())['2330']!.noTrade,
        containsAll(['2021-10', '2022-06', '2023-12']),
      );
    });

    test('a month found with no trade is asked once, by both '
        'exchanges, and never again', () async {
      // Listed in 2024: the year reports find 2021-10 to 2023-12 with no
      // trade.
      final exchanges = _Listed2024();
      List<String> monthsAsked() => [
        for (final u in exchanges.asked)
          if (!u.path.contains('FMSRFK'))
            if (u.queryParameters['date'] case final date?)
              date.replaceAll('/', '').substring(0, 6),
      ];
      bool beforeListing(String month) => int.parse(month) < 202401;
      final (_, chart) = await open(exchanges, kept: true);
      await chart.history('2330', DateTime.utc(2021, 10));
      expect(
        (await keptMonths())['2330']!.noTrade,
        containsAll(['2021-10', '2022-06', '2023-12']),
      );
      // Each of the 27 months asked once of each exchange.
      final first = monthsAsked().where(beforeListing).toList();
      expect(first.toSet(), hasLength(27));
      expect(first, hasLength(27 * 2));
      exchanges.asked.clear();
      final (_, again) = await open(exchanges, kept: true);
      await again.history('2330', DateTime.utc(2021, 10));
      expect(monthsAsked().where(beforeListing), isEmpty);
    });

    test('a stock moved from 上櫃 to 上市 keeps its TPEx closes, '
        'this run and the next', () async {
      final exchanges = _MovedIn2024();
      int before2024(List<(DateTime, double)> closes) =>
          closes.where((c) => c.$1.year < 2024).length;
      final (_, chart) = await open(exchanges, kept: true);
      final first = await chart.history('2330', DateTime.utc(2021, 10));
      expect(before2024(first), 27);
      // The months TPEx had are no longer marked as without trade.
      final marks = (await keptMonths())['2330']!.noTrade;
      expect(marks.where((m) => m.compareTo('2024') < 0), isEmpty);
      final (_, again) = await open(exchanges, kept: true);
      final second = await again.history('2330', DateTime.utc(2021, 10));
      expect(before2024(second), 27);
    });

    test("marks an earlier build wrote without the month's fetch are "
        'mended', () async {
      // TPEx down: the year reports mark 2021-10 to 2023-12, and no month
      // of them is kept, the state one build left.
      final exchanges = _MovedIn2024()..tpexDown = true;
      final (_, chart) = await open(exchanges, kept: true);
      await chart.history('2330', DateTime.utc(2021, 10));
      final kept = (await keptMonths())['2330']!;
      expect(kept.noTrade, contains('2023-12'));
      expect(kept.months.keys, isNot(contains('2023-12')));
      exchanges.tpexDown = false;
      final (_, again) = await open(exchanges, kept: true);
      final closes = await again.history('2330', DateTime.utc(2021, 10));
      expect(closes.where((c) => c.$1.year < 2024), hasLength(27));
    });

    test('a month\'s figure is drawn, never a close: kept when the '
        'days are refused, and none reaches net worth', () async {
      // Three months by day and three year reports, then refusals.
      final refusing = _Refusing(_FiveYears(), 3 + 3);
      final (ledger, chart) = await open(refusing, kept: true, held: ['2330']);
      await chart.refresh(force: true);
      final closes = await chart.history('2330', DateTime.utc(2024, 1));
      // 2024-01 .. 2026-06 drawn from figures, at each month's start.
      final figures = [
        for (final c in closes)
          if (c.$1.day == 1) c,
      ];
      expect(figures, hasLength(30));
      expect(figures.first, (DateTime.utc(2024, 1), 1.5));
      // Each named as a month's average, so the chart reads it as 均價;
      // no day is.
      expect(closes.averages, {for (final f in figures) f.$1});
      // Kept: every finished month the three year reports gave, 2024-01
      // to 2026-08, but for July and August, whose days are kept and
      // replace their figures.
      final kept = (await keptMonths())['2330']!;
      expect(kept.figures, hasLength(30));
      expect(kept.figures.keys, isNot(contains('2026-07')));
      expect(kept.months.keys, containsAll(['2026-07', '2026-08']));
      expect(
        ledger.marketData.history.closes.exactly(
          '2330',
          BusinessDate(2024, 1, 1),
        ),
        isNull,
      );
    });

    test('are none without a connection to the exchanges', () async {
      final (_, feed) = await open(_Exchanges(), gateway: false);
      expect(await feed.history('2330', DateTime.utc(2026, 8)), isEmpty);
    });
  });
}

/// [inner], each answer held until [release].
final class _Held implements MarketTransport {
  _Held(this.inner);

  final _Exchanges inner;
  final _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<MarketResponse> get(Uri uri) async {
    await _gate.future;
    return inner.get(uri);
  }
}

/// A pause between month reports that is over at once.
Future<void> _noPause(Duration gap) async {}
