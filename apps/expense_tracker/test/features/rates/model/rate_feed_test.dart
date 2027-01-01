import 'dart:async';
import 'dart:io';

import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/messages/rate_messages.dart';
import 'package:expense_tracker/src/core/platform/sync_job.dart';
import 'package:expense_tracker/src/features/rates/model/rate_feed.dart';
import 'package:expense_tracker/src/features/rates/model/rates_kept.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../../../support/rates.dart';

void main() {
  late DateTime now;
  late DateTime today;
  late FakeRatePort port;
  late RateFeed feed;

  setUp(() {
    now = DateTime.utc(2026, 12, 25, 9);
    today = DateTime.utc(2026, 12, 25);
    port = FakeRatePort([DateTime.utc(2026, 12, 18), today]);
    feed = RateFeed(
      RatesKept(),
      port: port,
      today: () => today,
      clock: () => now,
    );
  });
  tearDown(() => feed.dispose());

  test('the latest days of every place, the same request from every phone, '
      'whatever is shown', () async {
    feed.kept.show(['JPY']);
    port.gate = Completer<void>();
    final running = feed.refresh();
    expect(feed.busy, isTrue);
    port.gate!.complete();
    await running;
    expect((feed.busy, feed.problem), (false, null));
    expect(port.asked.single.$1, DateTime.utc(2026, 12, 15));
    expect(port.asked.single.$2, RatePlaces.all);
    // The yen's of the moment; the dollar's of the day, as it has none.
    expect(feed.kept.days.worthOf('JPY'), 0.199);
    expect(feed.kept.days.whenOf('JPY'), (day: today, at: FakeRatePort.at));
    expect(feed.kept.days.worthOf('USD'), 32);
  });

  test('those of the moment are asked for each time the page is opened a '
      'while later, the days\' once an hour or on another day; both '
      'outright', () async {
    Future<(int, int)> after(Duration wait, {bool force = false}) async {
      now = now.add(wait);
      await feed.refresh(force: force);
      return (port.nowAsked, port.asked.length);
    }

    expect(await after(Duration.zero), (1, 1));
    expect(await after(const Duration(minutes: 1)), (1, 1));
    port.moment = {'JPY': 0.198};
    expect(await after(const Duration(minutes: 1)), (2, 1));
    expect(feed.kept.days.worthOf('JPY'), 0.198);
    expect(await after(Duration.zero, force: true), (3, 2));
    expect(await after(const Duration(minutes: 59)), (4, 2));
    expect(await after(const Duration(minutes: 2)), (5, 3));
    today = DateTime.utc(2026, 12, 26);
    expect(await after(const Duration(minutes: 2)), (6, 4));
    expect(feed.kept.days.asOf, today);
  });

  test(
    'without the rates of the moment the days\' stand in, and it says '
    'so; without the days\' those of the moment do, and all is well',
    () async {
      port.nowError = const SocketException('no network');
      await feed.refresh();
      expect((feed.problem, feed.failed), (RateMessages.notNow, false));
      expect(feed.kept.days.worthOf('JPY'), 0.2);
      expect(feed.kept.days.whenOf('JPY'), (day: today, at: null));
      expect(ErrorLog.instance.entries.first.$2, contains(RateMessages.now));
      // The days stand, so it is still only the moment's that are missing.
      now = now.add(RateFeed.tryAgainAfter);
      await feed.refresh();
      expect(feed.problem, RateMessages.notNow);

      port
        ..nowError = null
        ..error = const SocketException('no network');
      await feed.refresh(force: true);
      expect(feed.problem, isNull);
      expect(feed.kept.days.worthOf('JPY'), 0.199);
    },
  );

  test('without a connection it says so, and that those kept are of the '
      'last time when there are any', () async {
    port.error = port.nowError = const SocketException('no network');
    await feed.refresh();
    expect(feed.problem, SyncJob.offline);

    port.error = port.nowError = null;
    await feed.refresh(force: true);
    port.error = port.nowError = const SocketException('no network');
    await feed.refresh(force: true);
    expect(feed.problem, RateMessages.kept);
    expect(feed.kept.days.worthOf('JPY'), 0.199);

    // Those of an earlier time, given in place of new ones.
    port
      ..error = null
      ..old = true;
    await feed.refresh(force: true);
    expect(feed.problem, RateMessages.kept);
  });

  test("a currency's year asks for that one alone, once a day", () async {
    final line = await feed.yearOf('JPY');
    expect(line!.days.map((d) => d.$2), [0.2, 0.2]);
    expect(line.old, isFalse);
    expect(port.asked.single.$1, DateTime.utc(2025, 12, 25));
    expect(port.asked.single.$2, ['JPY']);
    expect(await feed.yearOf('JPY'), same(line));
    expect(port.asked, hasLength(1));
    today = DateTime.utc(2026, 12, 26);
    await feed.yearOf('JPY');
    expect(port.asked, hasLength(2));
  });

  test('a year with a day after those shown looks for them again', () async {
    await feed.refresh();
    port.asked.clear();
    await feed.yearOf('JPY');
    expect(port.asked, hasLength(1), reason: 'to the same day');

    port.days = [...port.days, DateTime.utc(2026, 12, 26)];
    await feed.yearOf('USD');
    await pumpEventQueue();
    expect(port.asked.last.$2, RatePlaces.all);
    expect(feed.kept.days.asOf, DateTime.utc(2026, 12, 26));
  });

  test(
    'a year of an earlier time is shown as one, and asked for again',
    () async {
      port.old = true;
      expect((await feed.yearOf('JPY'))!.old, isTrue);
      await feed.yearOf('JPY');
      expect(port.asked, hasLength(2));
    },
  );

  test('a year that cannot be had is null, and in the diagnostics', () async {
    port.error = const SocketException('no network');
    expect(await feed.yearOf('JPY'), isNull);
    expect(ErrorLog.instance.entries.first.$2, contains(RateMessages.year));
  });

  test('without a way to them there is nothing to download', () async {
    final none = RateFeed(RatesKept());
    addTearDown(none.dispose);
    expect((none.canFetch, feed.canFetch), (false, true));
    await none.refresh(force: true);
    expect((none.busy, none.problem), (false, null));
    expect(await none.yearOf('JPY'), isNull);
  });
}
