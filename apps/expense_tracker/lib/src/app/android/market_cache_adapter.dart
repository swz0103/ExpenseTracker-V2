import 'dart:convert';
import 'dart:io';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:market/market_data.dart';

import 'platform_channel.dart';
import '../../core/ledger/app_holidays.dart';
import '../../core/time/app_clock.dart';
import '../../core/diagnostics/error_log.dart';
import '../../core/diagnostics/error_steps.dart';

/// The exchanges' day lists and the day's rates as Android's background
/// job last fetched them (`MarketWorker.kt`), so the closes are there
/// when the app opens rather than a few MiB later. A list still fresh is
/// read from [dir]; otherwise [inner] asks the network, and what it
/// brings is kept there too. Other addresses always go to the network.
final class CachedMarketTransport implements MarketTransport {
  CachedMarketTransport(this.inner, this.dir, {DateTime Function()? clock})
    : _clock = clock ?? AppClock.now;

  final MarketTransport inner;
  final Directory dir;
  final DateTime Function() _clock;

  /// The addresses kept, by the name of the file each is kept in, which
  /// the background job fetches.
  static final kept = {
    _twse: MarketDataGateway.twseUri,
    _tpex: MarketDataGateway.tpexUri,
    rateBoard: MarketDataGateway.ratesUri,
  };

  static const _twse = 'twse';
  static const _tpex = 'tpex';

  /// The day lists of the exchanges, by the names in [kept].
  static const stockLists = {_twse, _tpex};

  /// The day's rates, by their name in [kept].
  static const rateBoard = 'fx';

  /// The file an earlier version kept 臺灣銀行's board in, in a form no
  /// longer read.
  static const _oldRateFile = 'rates.txt';

  /// How long a day list that lacks the last session's closes is read
  /// before it is asked for again: TWSE's list of a day comes out the next
  /// morning, and the lists are a few MiB.
  static const behindMaxAge = Duration(hours: 1);

  /// How long the rates are kept: the central banks publish theirs at
  /// different hours of the day.
  static const rateMaxAge = Duration(hours: 6);

  /// How many sessions, from the last one on, the background job is told
  /// of each time the list is written: a week and a half, so it keeps
  /// the closes coming while the app stays closed that long.
  static const toldSessions = 8;

  /// How long a list may grow, as a share of the most that is read
  /// ([marketResponseLimit]), before the error log says so: while it is
  /// still read, as past the cap all its closes stop at once.
  static const notedShare = 0.7;

  /// The lists said to be near the cap this run, each once.
  final _large = <String>{};

  /// The job's half-written copy is `.worker.part` (`MarketWorker.kt`);
  /// the app's has its own name, so the two never write into one file.
  static const _partSuffix = '.app.part';

  /// The last session over at [now] ([lastSession]), then the next ones by
  /// the exchanges' days off: in all [toldSessions].
  static List<BusinessDate> sessionsFrom(DateTime now) {
    final days = [lastSession(now, AppHolidays.market)];
    while (days.length < toldSessions) {
      days.add(AppHolidays.market.nextBusinessDay(days.last).value);
    }
    return days;
  }

  /// Tells the background job what to fetch, a line each, tabs between:
  /// a name, an address, and when its kept copy goes stale by [fresh]'s
  /// rule: its most age in milliseconds, and, for the day lists, when each
  /// session is over (as instants in milliseconds, commas between) and its
  /// day as the lists write it: a copy of the last one over is kept, one
  /// of an earlier day only for its most age; the job only compares
  /// (`MarketWorker.kt`). The exchanges' day lists only
  /// while [stocks] are held, the rates only while an account is
  /// kept in another currency ([rates]); nothing for a ledger that needs
  /// neither. True when there is anything to fetch.
  Future<bool> writeList({required bool stocks, required bool rates}) async {
    final wanted = {if (stocks) ...stockLists, if (rates) rateBoard};
    final sessions = sessionsFrom(_clock());
    final over = [
      for (final day in sessions) marketCloseOn(day).millisecondsSinceEpoch,
    ].join(',');
    final days = sessions.map(rocText).join(',');
    await dir.create(recursive: true);
    final old = File('${dir.path}/$_oldRateFile');
    if (old.existsSync()) await old.delete();
    await File('${dir.path}/urls.txt').writeAsString(
      [
        for (final MapEntry(:key, :value) in kept.entries)
          if (wanted.contains(key))
            key == rateBoard
                ? '$key\t$value\t${rateMaxAge.inMilliseconds}\t'
                : '$key\t$value\t${behindMaxAge.inMilliseconds}\t$over\t$days',
      ].join('\n'),
    );
    return wanted.isNotEmpty;
  }

  /// The file [uri] is kept in, the one the background job writes; null
  /// for an address not kept.
  File? fileOf(Uri uri) {
    for (final MapEntry(:key, :value) in kept.entries) {
      if (value == uri) return File('${dir.path}/$key.txt');
    }
    return null;
  }

  /// Whether a copy fetched at [at] still stands. A day list by the day it
  /// is [of], not by when it was fetched: one of the last session
  /// ([lastSession]) has the latest closes until the next is over, and one
  /// of an earlier day, or that has none, stands [behindMaxAge]. The rates
  /// come through the day, so they are kept [rateMaxAge].
  bool fresh(Uri uri, DateTime at, {BusinessDate? of}) {
    final now = _clock();
    final age = now.difference(at);
    if (age.isNegative) return false;
    if (uri == MarketDataGateway.ratesUri) return age < rateMaxAge;
    if (of != null && of.compareTo(lastSession(now, AppHolidays.market)) >= 0) {
      return true;
    }
    return age < behindMaxAge;
  }

  /// The day of the day list kept in [file] ([dayOfList]), by its start
  /// alone, as the lists are a few MiB.
  static BusinessDate? _dayIn(File file) {
    final open = file.openSync();
    try {
      final start = open.readSync(listStartBytes);
      return dayOfList(utf8.decode(start, allowMalformed: true));
    } finally {
      open.closeSync();
    }
  }

  @override
  Future<MarketResponse> get(Uri uri) async {
    final file = fileOf(uri);
    if (file == null) return inner.get(uri);
    try {
      if (file.existsSync() &&
          fresh(uri, file.lastModifiedSync(), of: _dayIn(file))) {
        return _sized(uri, MarketResponse(200, await file.readAsString()));
      }
    } on FileSystemException catch (error, stack) {
      // Read from the network instead.
      ErrorLog.instance.record(ErrorSteps.marketCache, error, stack);
    }
    final response = await inner.get(uri);
    if (response.statusCode == 200) {
      try {
        await dir.create(recursive: true);
        final partial = File('${file.path}$_partSuffix');
        await partial.writeAsString(response.body);
        await partial.rename(file.path);
      } on FileSystemException catch (error, stack) {
        // Kept next time.
        ErrorLog.instance.record(ErrorSteps.marketCache, error, stack);
      }
    }
    return _sized(uri, response);
  }

  /// [reply], noting in the error log when it nears the cap ([notedShare]).
  MarketResponse _sized(Uri uri, MarketResponse reply) {
    if (reply.body.length <= marketResponseLimit * notedShare) return reply;
    for (final MapEntry(key: name, :value) in kept.entries) {
      if (value != uri || !_large.add(name)) continue;
      ErrorLog.instance.record(
        ErrorSteps.marketCache,
        // Exception to error data: this file's own name of the list.
        '$name near the size cap',
      );
    }
    return reply;
  }
}

/// Starts the background job that fetches the lists of `urls.txt`
/// (`MarketWorker.kt`), or stops it with `on: false`.
Future<void> androidMarketJob({required bool on}) =>
    platformChannel.invokeMethod<void>('marketJob', {'on': on});
