import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart' show LedgerVault, OpenVault;

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import '../formatting/json_fields.dart';
import 'one_at_a_time.dart';

/// A new recovery code of the ledger (one made with it, after a reset of
/// the keys, in place of one never shown, or asked for in settings) until
/// the person has seen it ([seen]). The old code no longer opens the
/// ledger once it is made, so it is never only in memory: it is sealed
/// beside the ledger under the keys it opens ([FileBox.recovery]), never
/// in plain form, and a lock before it is shown (the app left at 立即)
/// lets go of it in memory only; the next unlock shows it again (review
/// 135 MED-1, review 141 MED-1).
///
/// A code is sealed first as [next], before the keys change, and takes
/// the place of the one sealed before only once they have: a change that
/// fails leaves a code not yet seen and still good where it was (review
/// 141 LOW-2). The sealed key is the database key's, which every way of
/// opening the ledger reaches only through its master key.
///
/// What changes the files here runs one at a time, in the order asked
/// ([_inTurn]): two changes of the code at once leave sealed the one that
/// took effect, and [seen] takes away only the code the person saw, never
/// one made since (review 143 LOW-2). It is also the one writer of the
/// mark that the code was given ([given], [markGiven]).
final class UnseenRecovery {
  UnseenRecovery(LedgerVault vault, this.given)
    : _directory = vault.directory,
      _keyring = vault.keyringFile,
      file = File('${vault.directory.path}/$_name'),
      next = File('${vault.directory.path}/$_name.next');

  final Directory _directory;

  /// The ledger's keyring as it is kept (`LedgerVault.keyringFile`): what
  /// a sealed code is held to, not the keys an opening holds, which a
  /// change since may have left behind (review 147 MED-1).
  final File _keyring;

  /// The sealed code, with when the keys were reset for it.
  final File file;

  /// A code sealed for keys about to take effect ([change]).
  final File next;

  /// Kept once this ledger's recovery code has been given
  /// (`LedgerFolder.recoveryGiven`), so a backup leaving the phone, or
  /// the next opening without a password, does not make a new one.
  final File given;

  static const _name = 'recovery-unseen';

  String? _code;
  var _reset = false;
  DateTime? _resetAt;

  /// The changes asked for: each waits for the one before.
  final _inTurn = TakeTurns();

  /// Seals the code [make] gives under the keys it gives as [next], then
  /// [apply]s those keys to the ledger; once they are its, the code takes
  /// the place of the one sealed before. Returns what [apply] gave, with
  /// the code, not held: the caller holds or shows it. [resetAt] when the
  /// code comes with new keys. A failure of [apply] leaves [next], which
  /// the next unlock lets go (its keys do not open the ledger).
  Future<(T, String)> change<T>(
    Future<(UnlockedKeyring, String)> Function() make,
    Future<T> Function(UnlockedKeyring keys) apply, {
    DateTime? resetAt,
  }) => _inTurn(() async {
    final (keys, code) = await make();
    await _seal(keys, code, resetAt: resetAt);
    final applied = await apply(keys);
    await _promote();
    return (applied, code);
  });

  /// Replaces the recovery code of [open], marks it given and returns
  /// it, sealed before the keyring changes (the database key, and so the
  /// box, stay the same), not held: the screen that asked shows it. Once
  /// it has, nothing is thrown (review 143 LOW-4).
  ///
  /// Only while [still] holds: an opening locked meanwhile changes no
  /// keys, its own left behind by the next, and throws a [StateError];
  /// the code sealed for it is let go at the next unlock (review 147
  /// MED-1).
  Future<String> rotate(OpenVault open, {bool Function()? still}) async {
    final (_, code) = await change(
      () async {
        final rotated = await open.keys.rotateRecovery();
        return (rotated.unlocked, rotated.recoveryCode);
      },
      (keys) async {
        if (!(still?.call() ?? true)) {
          throw StateError('The ledger locked before its code changed.');
        }
        await open.updateKeys(keys);
      },
    );
    await markGiven();
    return code;
  }

  /// Seals [code] under the keys of [open], puts it in place and holds
  /// it; with [give], marks it given.
  Future<void> keep(OpenVault open, String code, {bool give = false}) async {
    await change(() async => (open.keys, code), (_) async {});
    hold(code);
    if (give) await markGiven();
  }

  /// A ledger without a password whose code was never given ([given]
  /// missing): the code sealed and not yet seen, when one opens [open],
  /// is the one given (a reset's keeps saying so, review 143 LOW-3);
  /// otherwise a new one is made ([rotate]). Held either way.
  Future<void> giveOnce(OpenVault open, KeyringCodec codec) async {
    if (given.existsSync()) return;
    await reopen(open, codec);
    if (_code == null) {
      hold(await rotate(open));
    } else {
      await markGiven();
    }
  }

  /// Done once every change asked for so far is: an opening reads the
  /// keyring after this, never while a change of the code may still
  /// write it (review 147 MED-1).
  Future<void> settled() => _inTurn(() async {});

  /// Notes that the code was given. Never thrown: one not noted only
  /// gives a code again.
  Future<void> markGiven() =>
      _inTurn(() => _noted(() => given.writeAsString('', flush: true)));

  /// Holds [code] for the screens to take ([take]).
  void hold(String code, {DateTime? resetAt}) {
    _code = code;
    _reset = resetAt != null;
    if (resetAt != null) _resetAt = resetAt;
  }

  /// After an unlock: the code sealed and not yet seen is held again;
  /// [next] first, which is the newer when the keys it was sealed for
  /// took effect. Never thrown, so the ledger opened is never left open
  /// and unheld (review 141 LOW-3).
  Future<void> reopen(OpenVault open, KeyringCodec codec) => _inTurn(() async {
    // Seals cut short (review 141 LOW-7).
    await _noted(() async {
      for (final f in _directory.listSync()) {
        final name = f.uri.pathSegments.last;
        if (name.startsWith(_name) && name.endsWith('.part')) {
          await _delete(File(f.path));
        }
      }
    });
    if (_code != null) return;
    final newer = await _read(next, open, codec);
    if (newer != null) {
      hold(newer.code, resetAt: newer.resetAt);
      await _promote();
      return;
    }
    final kept = await _read(file, open, codec);
    if (kept != null) hold(kept.code, resetAt: kept.resetAt);
  });

  /// Seals [code] under [keys] as [next], written in full under a name
  /// of its own before it is named.
  Future<void> _seal(
    UnlockedKeyring keys,
    String code, {
    DateTime? resetAt,
  }) async {
    final box = await FileBox.derive(keys, FileBox.recovery);
    final body = jsonEncode({
      'code': code,
      'resetAt': resetAt?.toUtc().toIso8601String(),
    });
    final tag = Random.secure().nextInt(1 << 30).toRadixString(36);
    final part = File('${file.path}.$tag.part');
    try {
      await part.writeAsBytes(
        await box.seal(_name, utf8.encode(body)),
        flush: true,
      );
      await part.rename(next.path);
    } on Object {
      await _delete(part);
      rethrow;
    }
  }

  /// The keys [next] was sealed for are the ledger's: it takes the place
  /// of the code sealed before. Never thrown: one left as [next] is taken
  /// up by the next unlock ([reopen]).
  Future<void> _promote() => _noted(() async {
    if (next.existsSync()) await next.rename(file.path);
  });

  /// The code sealed in [sealed] when it opens the ledger's keyring as
  /// it is kept ([_keyring]). One proven of other keys (sealed under
  /// them, or not opening that keyring) is let go, but only when [open]
  /// holds that keyring too: an opening whose keys a change has left
  /// behind proves nothing (review 147 MED-1). Any other failure keeps
  /// it for the next unlock.
  Future<({String code, DateTime? resetAt})?> _read(
    File sealed,
    OpenVault open,
    KeyringCodec codec,
  ) async {
    var held = false;
    try {
      if (!sealed.existsSync()) return null;
      final kept = Keyring.parse(await _keyring.readAsString());
      held = kept.encode() == open.keys.keyring.encode();
      final sealedCode = await _open(sealed, open.keys);
      await codec.unlockWithRecovery(kept, sealedCode.code);
      return sealedCode;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
      if (held && _stale(error)) await _delete(sealed);
      return null;
    }
  }

  /// What [sealed] holds, opened with [keys]; thrown when it cannot be.
  static Future<({String code, DateTime? resetAt})> _open(
    File sealed,
    UnlockedKeyring keys,
  ) async {
    final box = await FileBox.derive(keys, FileBox.recovery);
    final kept = JsonFields.decode(
      utf8.decode(await box.open(_name, await sealed.readAsBytes())),
    );
    final at = kept.text('resetAt');
    return (
      code: kept.need<String>('code'),
      resetAt: at == null ? null : DateTime.parse(at).toLocal(),
    );
  }

  /// Whether [error] proves the sealed code is not this ledger's now: a
  /// box of other keys, a body that is not one, or a code that does not
  /// open the keys.
  static bool _stale(Object error) => switch (error) {
    SecretBoxAuthenticationError() || FormatException() => true,
    KeyringException(error: KeyringError.wrongSecret) => true,
    _ => false,
  };

  /// The code to show, once; null when there is none.
  String? take() {
    final code = _code;
    _code = null;
    return code;
  }

  /// Whether the code [take] gives comes with new keys, once.
  bool takeReset() {
    final reset = _reset;
    _reset = false;
    return reset;
  }

  /// When the keys were last replaced in this run, taken just before.
  DateTime? get resetAt => _resetAt;

  /// The ledger locked: nothing is held in memory; the sealed code stays.
  void drop() {
    _code = null;
    _reset = false;
  }

  /// The person has seen [code]: its sealed copy, opened with [keys],
  /// goes; one of another code (made since, review 143 LOW-2), or that
  /// cannot be read, stays for the next unlock. One that cannot be
  /// deleted is noted, and shown once more after the next unlock.
  ///
  /// Deleted at once, with nothing awaited after the last one: once the
  /// sealed copy is gone, the turn is over, and the next (an unlock
  /// right after) never waits on a file's answer still on its way.
  Future<void> seen(String code, UnlockedKeyring keys) => _inTurn(() async {
    for (final sealed in [next, file]) {
      if (!sealed.existsSync()) continue;
      try {
        if ((await _open(sealed, keys)).code != code) continue;
        sealed.deleteSync();
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
      }
    }
  });

  /// Deletes [sealed]; a failure is noted, never thrown.
  static Future<void> _delete(File sealed) => _noted(() async {
    if (sealed.existsSync()) await sealed.delete();
  });

  /// Runs [step]; a failure is noted, never thrown.
  static Future<void> _noted(Future<void> Function() step) async {
    try {
      await step();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
    }
  }
}
