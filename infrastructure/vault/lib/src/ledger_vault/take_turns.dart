import 'dart:async';

import 'ledger_vault.dart' show LedgerVault;

/// Runs each piece of work handed to it after the one handed before has
/// ended, failed or not, in the order handed (the changes of the keys,
/// [LedgerVault.keyChanges]; the app's outbox).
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
