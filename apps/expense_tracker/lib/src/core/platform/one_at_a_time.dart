import 'dart:async';

export 'package:vault/ledger_vault.dart' show TakeTurns;

/// Runs a piece of work never twice at once: asked for while it runs, it
/// runs once more after, not beside it, however often it was asked
/// meanwhile, so what changed in between is still taken. Used for the
/// backups kept when the app is left.
final class OneAtATime {
  OneAtATime(this._work);

  final Future<void> Function() _work;

  Future<void>? _running;
  var _again = false;

  /// Whether the work is running now.
  bool get running => _running != null;

  /// Done when the runs asked for so far are, failed or not (the one who
  /// asked hears of a failure); at once when none runs.
  Future<void> get done =>
      (_running ?? Future<void>.value()).then((_) {}, onError: (Object _) {});

  /// [done], waited for at most [most]: true when the runs ended within
  /// it, false when the wait gave up on them (they go on all the same).
  Future<bool> doneWithin(Duration most) =>
      done.then((_) => true).timeout(most, onTimeout: () => false);

  /// Runs the work, or, while it runs, asks for one more run after it.
  /// Done when the last run asked for so far is.
  Future<void> run() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop();
  }

  Future<void> _loop() async {
    try {
      do {
        _again = false;
        await _work();
      } while (_again);
    } finally {
      _running = null;
    }
  }
}
