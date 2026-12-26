import 'dart:io';

import 'package:expense_tracker/src/app/android/market_cache_adapter.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';

final class _Network implements MarketTransport {
  var asked = 0;

  @override
  Future<MarketResponse> get(Uri uri) async {
    asked++;
    return const MarketResponse(200, '[]');
  }
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('market-cache-'));
  tearDown(() => dir.deleteSync(recursive: true));

  test(
    'a day list fetched after today\'s close is read from the phone',
    () async {
      // 16:00 in Taipei.
      final now = DateTime.utc(2026, 11, 16, 8);
      final network = _Network();
      final cache = CachedMarketTransport(network, dir, clock: () => now);
      final file = cache.fileOf(MarketDataGateway.twseUri)!;
      file.writeAsStringSync('kept');
      file.setLastModifiedSync(DateTime.utc(2026, 11, 16, 7));
      final read = await cache.get(MarketDataGateway.twseUri);
      expect(read.body, 'kept');
      expect(network.asked, 0);
    },
  );

  test('one fetched before the close is asked again, and kept', () async {
    final now = DateTime.utc(2026, 11, 16, 8);
    final network = _Network();
    final cache = CachedMarketTransport(network, dir, clock: () => now);
    final file = cache.fileOf(MarketDataGateway.twseUri)!;
    file.writeAsStringSync('old');
    file.setLastModifiedSync(DateTime.utc(2026, 11, 16, 3));
    final read = await cache.get(MarketDataGateway.twseUri);
    expect(read.body, '[]');
    expect(network.asked, 1);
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

  test(
    'the background job fetches only what the ledger needs (AND-05)',
    () async {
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
    },
  );

  test('each line tells the background job when its copy goes stale '
      '(review 21 finding 6)', () async {
    // 16:00 in Taipei, after the day's close.
    final now = DateTime.utc(2026, 11, 16, 8);
    final cache = CachedMarketTransport(_Network(), dir, clock: () => now);
    await cache.writeList(stocks: true, rates: true);
    final lines = File('${dir.path}/urls.txt').readAsLinesSync();
    // The day lists: 12 hours (12 * 3,600,000 = 43,200,000 ms) and eight
    // closes from today's, 2026-11-16 06:30 UTC = 1,794,810,600,000 ms, a
    // day (86,400,000 ms) apart, the last 2026-11-23 06:30 UTC =
    // 1,794,810,600,000 + 7 * 86,400,000 = 1,795,415,400,000.
    final twse = lines.first.split('\t');
    expect(twse[2], '43200000');
    final closes = twse[3].split(',');
    expect(closes, hasLength(8));
    expect(closes.first, '1794810600000');
    expect(closes[1], '1794897000000');
    expect(closes.last, '1795415400000');
    // The rates: 6 hours (21,600,000 ms), no closes.
    expect(lines.last.split('\t').sublist(2), ['21600000', '']);
  });

  test('before the day\'s close the job is told of the one before', () {
    // 11:00 in Taipei: yesterday's close, 2026-11-15 06:30 UTC.
    final closes = CachedMarketTransport.closesFrom(
      DateTime.utc(2026, 11, 16, 3),
    );
    expect(closes.first, DateTime.utc(2026, 11, 15, 6, 30));
    // 01:00 in Taipei on the 17th is still before that day's close.
    expect(
      CachedMarketTransport.closesFrom(DateTime.utc(2026, 11, 16, 17)).first,
      DateTime.utc(2026, 11, 16, 6, 30),
    );
    // Exactly at the close: that close.
    expect(
      CachedMarketTransport.closesFrom(DateTime.utc(2026, 11, 16, 6, 30)).first,
      DateTime.utc(2026, 11, 16, 6, 30),
    );
  });

  test('over Taipei\'s midnight, a month\'s and a year\'s end, the closes '
      'are the ones 06:30 UTC gave', () {
    // The rule as it was written here before the market owned it: the
    // Taipei day by hand, the close as 06:30 UTC.
    List<DateTime> before(DateTime now) {
      final utc = now.toUtc();
      final taipei = utc.add(const Duration(hours: 8));
      DateTime close(int days) =>
          DateTime.utc(taipei.year, taipei.month, taipei.day + days, 6, 30);
      final first = utc.isBefore(close(0)) ? -1 : 0;
      return [for (var i = 0; i < 8; i++) close(first + i)];
    }

    for (final start in [
      DateTime.utc(2026, 11, 16, 12), // 20:00 in Taipei, to its midnight
      DateTime.utc(2026, 11, 30, 12), // into December
      DateTime.utc(2026, 12, 31, 0), // into 2027
      DateTime.utc(2028, 2, 28, 12), // a leap day
    ]) {
      for (var minutes = 0; minutes <= 24 * 60; minutes += 15) {
        final now = start.add(Duration(minutes: minutes));
        expect(
          CachedMarketTransport.closesFrom(now),
          before(now),
          reason: '$now',
        );
      }
    }
    // 00:15 on 2027-01-01 in Taipei, still 2026 in UTC: the close before
    // is Taipei's 2026-12-31, the next its 2027-01-01.
    final closes = CachedMarketTransport.closesFrom(
      DateTime.utc(2026, 12, 31, 16, 15),
    );
    expect(closes.take(2), [
      DateTime.utc(2026, 12, 31, 6, 30),
      DateTime.utc(2027, 1, 1, 6, 30),
    ]);
  });

  test('a list is weighed by Taipei\'s day, not UTC\'s', () {
    // 00:30 on 2027-01-01 in Taipei: today's close is still to come, so
    // one fetched the evening before (UTC's same day) is fresh.
    final early = CachedMarketTransport(
      _Network(),
      dir,
      clock: () => DateTime.utc(2026, 12, 31, 16, 30),
    );
    expect(
      early.fresh(MarketDataGateway.twseUri, DateTime.utc(2026, 12, 31, 7)),
      isTrue,
    );
    // 23:59 on 2026-12-31 in Taipei: that day's close is past; one
    // fetched before it is stale, one after it fresh.
    final late = CachedMarketTransport(
      _Network(),
      dir,
      clock: () => DateTime.utc(2026, 12, 31, 15, 59),
    );
    expect(
      late.fresh(MarketDataGateway.twseUri, DateTime.utc(2026, 12, 31, 6)),
      isFalse,
    );
    expect(
      late.fresh(MarketDataGateway.twseUri, DateTime.utc(2026, 12, 31, 6, 31)),
      isTrue,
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

  test('the kept ages are the ones the rule uses', () {
    final now = DateTime.utc(2026, 11, 16, 8);
    final cache = CachedMarketTransport(_Network(), dir, clock: () => now);
    // Rates: 5 h 59 min old is fresh, 6 h is not.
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
        now.subtract(CachedMarketTransport.rateMaxAge),
      ),
      isFalse,
    );
    expect(CachedMarketTransport.stockMaxAge, const Duration(hours: 12));
  });
}
