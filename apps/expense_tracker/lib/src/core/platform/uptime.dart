import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';

/// Time since the phone started, which no setting can move: `boot` names
/// this start of the phone, `up` is how long it has run, sleep included.
typedef Uptime = ({String boot, Duration up});

/// Reads the phone's [Uptime]; null where there is no such clock.
typedef UptimeSource = Future<Uptime?> Function();

/// Where the app reads the phone's [Uptime] for what must not be hurried
/// by setting the clock on (the trash, review 134 #1): the phone's, given
/// at the composition root ([use]), read again whenever [read]; between
/// readings, the last one and a stopwatch (which may miss the phone's
/// sleep, so it only ever says less time passed).
///
/// Where the phone's cannot be read, the app's own run stands in: a name
/// for this run, and a stopwatch since it began. Each start of the app
/// then counts as a start of the phone.
abstract final class AppUptime {
  static UptimeSource? _source;
  static Uptime? _last;
  static final _sinceLast = Stopwatch();

  /// This run of the app, for where the phone's uptime is not read.
  static final _run = 'run-${Random().nextInt(1 << 30)}';
  static final _runWatch = Stopwatch()..start();

  /// The uptime could not be read once: noted once, and this run's own
  /// stands in for the rest of it.
  static var _failed = false;

  /// Makes [source] where the uptime is read from: the phone's, at the
  /// composition root, or a test's.
  static void use(UptimeSource? source) {
    _source = source;
    _last = null;
    _failed = false;
  }

  /// Puts back none: each run of the app its own start, as in tests.
  @visibleForTesting
  static void reset() => use(null);

  /// Reads the uptime again, and gives it.
  static Future<Uptime> read() async {
    final source = _source;
    if (source != null && !_failed) {
      try {
        if (await source() case final found?) {
          _last = found;
          _sinceLast
            ..reset()
            ..start();
        }
      } on Object catch (error, stack) {
        _failed = true;
        ErrorLog.instance.record(ErrorSteps.trashExpiry, error, stack);
      }
    }
    return now();
  }

  /// The uptime now, from the last [read]: never more than has passed.
  static Uptime now() => switch (_last) {
    final last? => (boot: last.boot, up: last.up + _sinceLast.elapsed),
    null => (boot: _run, up: _runWatch.elapsed),
  };

  /// The uptime now ([now]), and whether the phone told it (`told`), or
  /// this run of the app stands in (review 139, LOW-3): the phone's
  /// never goes back in one start of it.
  static ({String boot, Duration up, bool told}) told() {
    final (:boot, :up) = now();
    return (boot: boot, up: up, told: _last != null);
  }
}
