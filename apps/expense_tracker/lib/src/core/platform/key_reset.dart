import 'dart:io';

import 'package:vault/ledger_vault.dart';

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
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

  /// Whether a reset runs now: a lock waits for it (the cover says so).
  bool get running => _running;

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
  /// MED-1), and held for the screens once they have. Sealed apart from
  /// a code not yet seen, which stays where it is until the keys have
  /// changed: a reset that fails leaves it good (review 141 LOW-2).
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
    // The keys changed: the old store is closed and [next] open. What is
    // left is done as well as it can be and never thrown, so [next] is
    // always held and the screens never say the keys stayed as they were
    // (review 141 LOW-1). Each one left undone is taken up later: the
    // code sealed as `next` by the next unlock, the sealed key by
    // `QuickKey.open`, a missing mark by giving a code again.
    await _unseen.promote();
    if (quick) await _after(() => _quick.next.rename(_quick.sealed.path));
    await _after(() => _given.writeAsString('', flush: true));
    _unseen.hold(reset.recoveryCode, resetAt: at);
    return next;
  }

  /// Runs [step], after the keys changed; a failure is noted.
  static Future<void> _after(Future<Object?> Function() step) async {
    try {
      await step();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.keyResetAfter, error, stack);
    }
  }
}
