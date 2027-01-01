import 'package:flutter/foundation.dart';

export 'package:domain/investments.dart' show PriceHistory, PriceLine;

import '../diagnostics/error_log.dart';
import '../time/app_clock.dart';

/// Something the app fetches or sends outside the phone, such as closing
/// prices or a backup on Google Drive: whether it is at work, when it last
/// worked, and why it did not. A failure is never kept quiet: it is noted
/// for 效能與診斷 and shown where the connector's data is shown.
abstract class SyncJob extends ChangeNotifier {
  SyncJob(this.label, {this.gap = Duration.zero, DateTime Function()? clock})
    : clock = clock ?? AppClock.now;

  /// What it is called on screen and in the diagnostics, such as 收盤價.
  final String label;

  /// How long after a run another waits, unless asked for outright.
  final Duration gap;

  /// The time now.
  @protected
  final DateTime Function() clock;

  bool get busy => _busy;
  var _busy = false;

  /// Why the last run did not work, in words for the person; null when
  /// it did.
  String? get problem => _problem;
  String? _problem;

  /// Whether the last run threw, rather than answering with a [problem]
  /// of its own: nothing came back at all.
  bool get failed => _failed;
  var _failed = false;

  /// What a run that threw says of itself.
  static const offline = '沒有連上，稍後再試';

  DateTime? _lastTry;

  /// Fetches or sends now; without [force], only when [gap] has passed
  /// since the last try.
  Future<void> refresh({bool force = false});

  /// Runs [work] as one try. [work] returns a problem to show, or null
  /// when all went well; a thrown error is shown as [failure].
  @protected
  Future<void> attempt(
    Future<String?> Function() work, {
    required bool force,
    String failure = offline,
  }) async {
    final last = _lastTry;
    if (_busy || (!force && last != null && clock().difference(last) < gap)) {
      return;
    }
    _busy = true;
    _lastTry = clock();
    notifyListeners();
    try {
      _problem = await work();
      _failed = false;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(label, error, stack);
      _problem = failure;
      _failed = true;
    } finally {
      _busy = false;
      // Let go while at work (the ledger locked): no one is told.
      if (!_gone) notifyListeners();
    }
  }

  /// Let go: a try under way ends without telling anyone.
  var _gone = false;

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}
