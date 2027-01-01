import 'dart:async';

import 'package:core/time/utc_days.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/messages/rate_messages.dart';
import '../../../core/platform/sync_job.dart';
import '../../../core/time/app_clock.dart';
import 'rates_kept.dart';

/// Where the rates come from.
abstract interface class RatePort {
  /// What one unit of each of [codes] was worth in NT$ on each day since
  /// [from]; `old` when they are those of an earlier time, because there
  /// were none to be had now. Throws when there are none at all.
  Future<({List<RatesOn> days, bool old})> since(
    DateTime from,
    List<String> codes,
  );

  /// What one unit of each of [codes] is worth at this moment, on [today],
  /// with when each was; one there is no rate of is left out. Throws when
  /// they cannot be had.
  Future<RatesOn> now(DateTime today, List<String> codes);
}

/// The rates 匯率 shows, downloaded into [kept] when the page is opened or
/// come back to: those of the moment, and the banks' of the latest days,
/// which the moves are against and which stand in for the moment's; of
/// every place there is, the same requests from every phone. And a
/// currency's year when its 走勢 is opened, which does say which currency
/// (docs/privacy.md). The book's own rates are not these but the market
/// job's.
final class RateFeed extends SyncJob {
  RateFeed(this.kept, {this._port, DateTime Function()? today, super.clock})
    : _today = today ?? AppClock.today,
      super(RateMessages.job, gap: tryAgainAfter);

  /// How long after a try the next one waits, unless asked for outright:
  /// as long as the site's own rates stand.
  static const tryAgainAfter = Duration(minutes: 2);

  /// How long the banks' days stand: they change once a day.
  static const daysStand = Duration(hours: 1);

  final RatesKept kept;

  /// None in most tests: nothing is downloaded there.
  final RatePort? _port;
  final DateTime Function() _today;

  bool get canFetch => _port != null;

  /// When the banks' days were last had, and on which day.
  (DateTime, DateTime)? _daysHad;

  bool get _daysStand => switch (_daysHad) {
    (final at, final day) =>
      day == _today() && clock().difference(at) < daysStand,
    null => false,
  };

  @override
  Future<void> refresh({bool force = false}) async {
    final port = _port;
    if (port == null) return;
    await attempt(() async {
      // Each on its own: one that cannot be had costs only itself.
      final (days, now) = await (
        !force && _daysStand ? Future.value(true) : _part(_fetchDays(port)),
        _part(_fetchNow(port), RateMessages.now),
      ).wait;
      if (now) return null;
      // Nothing of today at all: those kept, if any, are of before.
      if (!days) return kept.days.isEmpty ? SyncJob.offline : RateMessages.kept;
      return RateMessages.notNow;
    }, force: force);
  }

  /// Whether [fetched] came and is new; why not is in the diagnostics, as
  /// [name].
  Future<bool> _part(
    Future<bool> fetched, [
    String name = RateMessages.job,
  ]) async {
    try {
      return await fetched;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(name, error, stack);
      return false;
    }
  }

  Future<bool> _fetchDays(RatePort port) async {
    final today = _today();
    final from = today.subtract(const Duration(days: RateDays.span));
    final (:days, :old) = await port.since(dayOf(from), RatePlaces.all);
    kept.keep(days: RateDays(days));
    if (!old) _daysHad = (clock(), today);
    return !old;
  }

  Future<bool> _fetchNow(RatePort port) async {
    kept.keep(now: await port.now(_today(), RatePlaces.all));
    return true;
  }

  /// The years read today, by currency: opened again, a line is there at
  /// once.
  final _years = <String, (DateTime, RateLine)>{};

  /// Looks for the latest days again when [line], just read, has a day
  /// after them: the page draws it to their last day, not past it.
  void _follow(RateLine line) {
    final shown = kept.days.asOf, last = line.days.lastOrNull?.$1;
    if (shown != null && last != null && last.isAfter(shown)) {
      unawaited(refresh(force: true));
    }
  }

  /// What [code] was worth on each day of the last year; null when that
  /// cannot be had now.
  Future<RateLine?> yearOf(String code) async {
    final port = _port;
    if (port == null) return null;
    final today = _today();
    if (_years[code] case (final read, final line) when read == today) {
      return line;
    }
    try {
      final (:days, :old) = await port.since(yearBefore(today), [code]);
      final line = RateLine([
        for (final on in days)
          if (on.worth[code] case final worth?) (on.day, worth),
      ], old: old);
      if (!old) _years[code] = (today, line);
      _follow(line);
      return line;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(RateMessages.year, error, stack);
      return null;
    }
  }
}
