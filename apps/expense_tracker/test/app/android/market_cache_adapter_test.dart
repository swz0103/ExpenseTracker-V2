import 'dart:io';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:expense_tracker/src/app/android/market_cache_adapter.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';

final class _Network implements MarketTransport {
  _Network([this.body = '[]']);

  final String body;
  var asked = 0;

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked++;
    return MarketResponse(200, body);
  }
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('market-cache-'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// What a kept list of [day] (`1151116`) is read as, fetched at [at] and
  /// asked for at [now]: 'kept' from the phone, 'asked' from the network.
  Future<String> read(
    String day, {
    required DateTime at,
    required DateTime now,
  }) async {
    final network = _Network();
    final cache = CachedMarketTransport(network, dir, clock: () => now);
    final list = '[{"Date":"$day","Code":"2330"}]';
    cache.fileOf(MarketDataGateway.twseUri)!
      ..writeAsStringSync(list)
      ..setLastModifiedSync(at);
    final reply = await cache.get(MarketDataGateway.twseUri);
    expect(reply.body, network.asked == 0 ? list : '[]');
    return network.asked == 0 ? 'kept' : 'asked';
  }

  /// [hour] in Taipei on [day] of November 2026; the 16th is a Monday.
  DateTime taipei(int day, int hour, [int minute = 0]) =>
      DateTime.utc(2026, 11, day, hour - 8, minute);

  test('a list of the last session is read from the phone until the next '
      'is over, however old the copy', () async {
    // Monday's, out at 05:20 on Tuesday.
    final at = taipei(17, 5, 20);
    for (final now in [taipei(17, 9, 30), taipei(17, 13), taipei(17, 14, 29)]) {
      expect(
        await read('1151116', at: at, now: now),
        'kept',
        reason: '$now',
      );
    }
    for (final now in [taipei(17, 14, 30), taipei(17, 20)]) {
      expect(
        await read('1151116', at: at, now: now),
        'asked',
        reason: '$now',
      );
    }
    // Friday's over the weekend, to Monday's close.
    expect(
      await read('1151113', at: taipei(14, 6), now: taipei(16, 14)),
      'kept',
    );
  });

  test('a list fetched after the close but still of the day before is asked '
      'for again within the day', () async {
    // Friday's list, fetched at 15:00 on Monday as TWSE still had it.
    final at = taipei(16, 15);
    // Within the hour: the lists are a few MiB.
    expect(await read('1151113', at: at, now: taipei(16, 15, 59)), 'kept');
    for (final now in [
      taipei(16, 16),
      taipei(16, 20),
      taipei(17, 5),
      taipei(17, 9, 30),
    ]) {
      expect(
        await read('1151113', at: at, now: now),
        'asked',
        reason: '$now',
      );
    }
  });

  test('on a day off in the exchanges\' table the list of the day before '
      'stands', () async {
    // 2027-01-01, 20:00 in Taipei.
    expect(
      await read(
        '1151231',
        at: DateTime.utc(2026, 12, 31, 21, 30),
        now: DateTime.utc(2027, 1, 1, 12),
      ),
      'kept',
    );
  });

  test('a page kept that is no list stands an hour, not the day', () async {
    final now = taipei(17, 9);
    final network = _Network();
    final cache = CachedMarketTransport(network, dir, clock: () => now);
    final file = cache.fileOf(MarketDataGateway.tpexUri)!
      ..writeAsStringSync('<html>')
      ..setLastModifiedSync(taipei(17, 8));
    expect((await cache.get(MarketDataGateway.tpexUri)).body, '[]');
    expect(file.readAsStringSync(), '[]');
  });

  test('a list that cannot be kept is still answered, and the fault is in '
      'the error log', () async {
    final network = _Network();
    // A file where the cache's folder should be: nothing can be kept.
    final blocked = File('${dir.path}/blocked')..writeAsStringSync('x');
    final cache = CachedMarketTransport(network, Directory(blocked.path));
    final before = ErrorLog.instance.count;
    final read = await cache.get(MarketDataGateway.twseUri);
    expect(read.body, '[]');
    expect(network.asked, 1);
    expect(ErrorLog.instance.count, greaterThan(before));
    expect(ErrorLog.instance.entries.first.$2, startsWith('行情快取：'));
  });

  test('the list for the background job names each kept address', () async {
    final cache = CachedMarketTransport(_Network(), dir);
    expect(await cache.writeList(stocks: true, rates: true), isTrue);
    final lines = File('${dir.path}/urls.txt').readAsLinesSync();
    expect(lines, hasLength(3));
    expect(lines.first, startsWith('twse\thttps://openapi.twse.com.tw/'));
  });

  test('the board an earlier version kept, in a form no longer read, is '
      'let go of', () async {
    final old = File('${dir.path}/rates.txt')..writeAsStringSync('幣別');
    await CachedMarketTransport(
      _Network(),
      dir,
    ).writeList(stocks: false, rates: false);
    expect(old.existsSync(), isFalse);
  });

  test('the background job fetches only what the ledger needs', () async {
    final cache = CachedMarketTransport(_Network(), dir);
    final list = File('${dir.path}/urls.txt');
    List<String> names() => [
      for (final line in list.readAsLinesSync()) line.split('\t').first,
    ];
    expect(await cache.writeList(stocks: true, rates: false), isTrue);
    expect(names(), ['twse', 'tpex']);
    expect(await cache.writeList(stocks: false, rates: true), isTrue);
    expect(names(), ['fx']);
    // No holdings and no foreign account: nothing, and the job is stopped.
    expect(await cache.writeList(stocks: false, rates: false), isFalse);
    expect(list.readAsStringSync(), isEmpty);
  });

  test('each line tells the background job when its copy goes stale', () async {
    // 16:00 in Taipei on Monday 2026-11-16, after the day's close.
    final cache = CachedMarketTransport(
      _Network(),
      dir,
      clock: () => taipei(16, 16),
    );
    await cache.writeList(stocks: true, rates: true);
    final lines = File('${dir.path}/urls.txt').readAsLinesSync();
    // The day lists: an hour (3,600,000 ms) while behind, and eight
    // sessions from today's, over at 2026-11-16 06:30 UTC =
    // 1,794,810,600,000 ms: five days a day (86,400,000 ms) apart, then
    // Monday's, three days after Friday's.
    final twse = lines.first.split('\t');
    expect(twse[2], '3600000');
    expect(twse[3].split(','), [
      '1794810600000',
      '1794897000000',
      '1794983400000',
      '1795069800000',
      '1795156200000',
      '1795415400000',
      '1795501800000',
      '1795588200000',
    ]);
    expect(
      twse[4],
      '1151116,1151117,1151118,1151119,1151120,1151123,1151124,1151125',
    );
    // The rates: 6 hours (21,600,000 ms), no sessions.
    expect(lines.last.split('\t').sublist(2), ['21600000', '']);
  });

  test('the job is told of the last session over, then the next by the '
      'exchanges\' days off', () {
    // 11:00 in Taipei on Monday: Friday's, then today's.
    expect(CachedMarketTransport.sessionsFrom(taipei(16, 11)).take(2), [
      BusinessDate(2026, 11, 13),
      BusinessDate(2026, 11, 16),
    ]);
    // At the close itself: today's.
    expect(
      CachedMarketTransport.sessionsFrom(taipei(16, 14, 30)).first,
      BusinessDate(2026, 11, 16),
    );
    // 00:15 on 2027-01-01 in Taipei, still 2026 in UTC: New Year's Eve's;
    // the 1st is off and a weekend follows, so Monday the 4th's next.
    expect(
      CachedMarketTransport.sessionsFrom(DateTime.utc(2026, 12, 31, 16, 15))
          .take(2),
      [BusinessDate(2026, 12, 31), BusinessDate(2027, 1, 4)],
    );
  });

  test('the app keeps its half-written copy apart from the job\'s', () async {
    final now = DateTime.utc(2026, 11, 16, 8);
    final cache = CachedMarketTransport(_Network(), dir, clock: () => now);
    // The job's copy half written: the app neither reads nor overwrites it.
    final job = File('${dir.path}/twse.txt.worker.part')
      ..writeAsStringSync('half');
    await cache.get(MarketDataGateway.twseUri);
    expect(job.readAsStringSync(), 'half');
    expect(File('${dir.path}/twse.txt').readAsStringSync(), '[]');
    expect(File('${dir.path}/twse.txt.app.part').existsSync(), isFalse);
  });

  test('a list nearing the size no longer read is noted once a run, while '
      'it still reads', () async {
    final now = DateTime.utc(2026, 11, 16, 8);
    Future<List<String>> noted(int length) async {
      ErrorLog.instance.clear();
      final list = '[{"Date":"1151116"}]'.padRight(length);
      final cache = CachedMarketTransport(
        _Network(list),
        dir,
        clock: () => now,
      );
      // From the network, then twice from the phone.
      for (var read = 0; read < 3; read++) {
        final reply = await cache.get(MarketDataGateway.tpexUri);
        expect(reply.body, hasLength(length));
      }
      File('${dir.path}/tpex.txt').deleteSync();
      return [for (final (_, text) in ErrorLog.instance.entries) text];
    }

    // 16 x 1024 x 1024 x 0.7 = 11,744,051.2 characters.
    expect(await noted(11744051), isEmpty);
    expect(await noted(11744052), ['行情快取：String: tpex near the size cap']);
  });

  test('the rates are kept six hours', () {
    final now = DateTime.utc(2026, 11, 16, 8);
    final cache = CachedMarketTransport(_Network(), dir, clock: () => now);
    // 5 h 59 min old is fresh, 6 h is not.
    expect(
      cache.fresh(
        MarketDataGateway.ratesUri,
        now.subtract(const Duration(hours: 5, minutes: 59)),
      ),
      isTrue,
    );
    expect(
      cache.fresh(
        MarketDataGateway.ratesUri,
        now.subtract(const Duration(hours: 6)),
      ),
      isFalse,
    );
  });
}
