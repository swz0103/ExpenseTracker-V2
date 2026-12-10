import 'dart:io';

import 'package:vault/ledger_vault.dart';

import '../time/app_clock.dart';
import 'quick_key.dart';
import 'unseen_recovery.dart';

/// A reset of the ledger's keys while it runs (`Startup.resetKeys`): the
/// new keys and their recovery code, and a lock asked for meanwhile,
/// which waits for it so the store is not closed under it (review 135
/// LOW-1).
final class KeyReset {
  KeyReset(this._vault, this._quick, this._unseen, this._given);

  final LedgerVault _vault;
  final QuickKey _quick;
  final UnseenRecovery _unseen;

  /// The mark that the recovery code was given (`LedgerFolder`).
  final File _given;

  var _running = false;
  var _lockAsked = false;

  /// A reset the ledger locked during, or just before, failed: the keys
  /// stayed as they were, which the next unlock says ([takeUndone]).
  var _undone = false;

  /// The ledger locked before the reset began: nothing changed, and the
  /// screen that asked is gone.
  StateError lockedBefore() {
    _undone = true;
    return StateError('The ledger locked before its keys were reset.');
  }

  /// A lock is asked for: false when nothing runs, and it may close now;
  /// true when it waits for the reset ([takeLockAsked]).
  bool askLock() {
    if (_running) _lockAsked = true;
    return _running;
  }

  /// Whether a lock was asked for while the reset ran, once.
  bool takeLockAsked() {
    final asked = _lockAsked;
    _lockAsked = false;
    return asked;
  }

  /// Whether a reset the ledger locked during failed, once.
  bool takeUndone() {
    final was = _undone;
    _undone = false;
    return was;
  }

  /// Replaces every key of [open]: [password] is the one in use, which
  /// keeps opening it; with [quick] (no password) a new sealed key. The
  /// new recovery code is sealed before the keys change, so whatever
  /// stops the app the code that opens them is not lost (review 135
  /// MED-1), and held for the screens once they have.
  Future<OpenVault> run(
    OpenVault open,
    String? password, {
    required bool quick,
  }) async {
    _running = true;
    try {
      return await _run(open, password, quick: quick);
    } on Object {
      if (_lockAsked) _undone = true;
      rethrow;
    } finally {
      _running = false;
    }
  }

  Future<OpenVault> _run(
    OpenVault open,
    String? password, {
    required bool quick,
  }) async {
    final String secret;
    if (quick) {
      secret = QuickKey.newSecret();
    } else {
      if (password == null) throw ArgumentError.notNull('password');
      // Throws for a wrong one, before anything changes.
      await _vault.codec.unlockWithPassword(open.keys.keyring, password);
      secret = password;
    }
    final at = AppClock.now();
    final reset = await open.keys.reset(password: secret);
    await _unseen.seal(reset.unlocked, reset.recoveryCode, resetAt: at);
    if (quick) await _quick.write(_quick.next, secret);
    final OpenVault next;
    try {
      next = await _vault.resetKeys(open, reset.unlocked);
    } on Object {
      if (quick && _quick.next.existsSync()) await _quick.next.delete();
      rethrow;
    }
    if (quick) await _quick.next.rename(_quick.sealed.path);
    await _given.writeAsString('', flush: true);
    _unseen.hold(reset.recoveryCode, resetAt: at);
    return next;
  }
}
