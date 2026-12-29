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
}

/// The rates 匯率 shows, downloaded into [kept] when the page is opened:
/// the latest days of every place there is, the same request from every
/// phone; and a currency's year when its 走勢 is opened, which does say
/// which currency (docs/privacy.md). The book's own rates are not these
/// but the market job's.
final class RateFeed extends SyncJob {
  RateFeed(this.kept, {this._port, DateTime Function()? today, super.clock})
    : _today = today ?? AppClock.today,
      super(RateMessages.job, gap: tryAgainAfter);

  /// How long after a try the next one waits, unless asked for outright:
  /// the banks' rates change once a day.
  static const tryAgainAfter = Duration(hours: 1);

  final RatesKept kept;

  /// None in most tests: nothing is downloaded there.
  final RatePort? _port;
  final DateTime Function() _today;

  bool get canFetch => _port != null;

  @override
  Future<void> refresh({bool force = false}) async {
    final port = _port;
    if (port == null) return;
    await attempt(
      () async {
        final from = _today().subtract(const Duration(days: RateDays.span));
        final (:days, :old) = await port.since(dayOf(from), RatePlaces.all);
        kept.keep(RateDays(days));
        return old ? RateMessages.kept : null;
      },
      force: force,
      failure: kept.days.isEmpty ? SyncJob.offline : RateMessages.kept,
    );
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
