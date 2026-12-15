import 'dart:async';

/// Runs a piece of work never twice at once: asked for while it runs, it
/// runs once more after, not beside it, however often it was asked
/// meanwhile, so what changed in between is still taken. Used for the
/// backups kept when the app is left (ARC-05).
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

/// Runs each piece of work handed to it after the one handed before has
/// ended, failed or not, in the order handed (`UnseenRecovery`, `Outbox`).
/// One handed while none runs starts at once, with nothing chained to an
/// earlier one: a step never waits on a future of another zone (a test's
/// fake clock) that has long ended.
final class TakeTurns {
  var _busy = false;
  final _waiting = <Completer<void>>[];

  /// Runs [step] in its turn; what it gives or throws is the answer.
  Future<T> call<T>(Future<T> Function() step) async {
    if (_busy) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _busy = true;
    try {
      return await step();
    } finally {
      // The turn goes on to the next, or the line is free.
      if (_waiting.isEmpty) {
        _busy = false;
      } else {
        _waiting.removeAt(0).complete();
      }
    }
  }
}
