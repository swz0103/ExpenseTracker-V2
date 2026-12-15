import 'dart:convert';
import 'dart:io';

import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart' show OpenVault;

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import '../formatting/json_fields.dart';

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
/// the place of the one sealed before only once they have ([promote]):
/// a change that fails leaves a code not yet seen and still good where
/// it was (review 141 LOW-2). The sealed key is the database key's, which
/// every way of opening the ledger reaches only through its master key.
final class UnseenRecovery {
  UnseenRecovery(Directory directory)
    : file = File('${directory.path}/$_name'),
      next = File('${directory.path}/$_name.next');

  /// The sealed code, with when the keys were reset for it.
  final File file;

  /// A code sealed for keys about to take effect ([seal]).
  final File next;

  static const _name = 'recovery-unseen';

  /// Where [seal] writes before it names the file whole.
  File get _part => File('${file.path}.part');

  String? _code;
  var _reset = false;
  DateTime? _resetAt;

  /// Seals [code] under [keys] as [next], written in full before it is
  /// named; [resetAt] when it comes with new keys. Not yet in place of
  /// the one sealed before, nor held: that is [promote] and [hold], once
  /// [keys] are the ledger's.
  Future<void> seal(
    UnlockedKeyring keys,
    String code, {
    DateTime? resetAt,
  }) async {
    final box = await FileBox.derive(keys, FileBox.recovery);
    final body = jsonEncode({
      'code': code,
      'resetAt': resetAt?.toUtc().toIso8601String(),
    });
    final part = _part;
    await part.writeAsBytes(
      await box.seal(_name, utf8.encode(body)),
      flush: true,
    );
    await part.rename(next.path);
  }

  /// The keys [next] was sealed for are the ledger's: it takes the place
  /// of the code sealed before. Never thrown: one left as [next] is taken
  /// up by the next unlock ([reopen]).
  Future<void> promote() async {
    try {
      if (next.existsSync()) await next.rename(file.path);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
    }
  }

  /// [seal]s [code] under the keys of [open], puts it in place and holds
  /// it.
  Future<void> keep(OpenVault open, String code) async {
    await seal(open.keys, code);
    await promote();
    hold(code);
  }

  /// Replaces the recovery code of [open] and returns the new one, sealed
  /// before the keyring changes (the database key, and so the box, stay
  /// the same), not held: the screen that asked shows it.
  Future<String> rotate(OpenVault open) async {
    final rotated = await open.keys.rotateRecovery();
    await seal(rotated.unlocked, rotated.recoveryCode);
    await open.updateKeys(rotated.unlocked);
    await promote();
    return rotated.recoveryCode;
  }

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
  Future<void> reopen(OpenVault open, KeyringCodec codec) async {
    // A seal cut short (review 141 LOW-7).
    await _delete(_part);
    if (_code != null) return;
    final newer = await _read(next, open, codec);
    if (newer != null) {
      hold(newer.code, resetAt: newer.resetAt);
      await promote();
      return;
    }
    final kept = await _read(file, open, codec);
    if (kept != null) hold(kept.code, resetAt: kept.resetAt);
  }

  /// The code sealed in [sealed] when it opens the ledger's keys. One
  /// proven of other keys (sealed under them, or not opening these) is
  /// let go; any other failure keeps it for the next unlock.
  Future<({String code, DateTime? resetAt})?> _read(
    File sealed,
    OpenVault open,
    KeyringCodec codec,
  ) async {
    try {
      if (!sealed.existsSync()) return null;
      final box = await FileBox.derive(open.keys, FileBox.recovery);
      final kept = JsonFields.decode(
        utf8.decode(await box.open(_name, await sealed.readAsBytes())),
      );
      final code = kept.need<String>('code');
      await codec.unlockWithRecovery(open.keys.keyring, code);
      final at = kept.text('resetAt');
      return (
        code: code,
        resetAt: at == null ? null : DateTime.parse(at).toLocal(),
      );
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
      if (_stale(error)) await _delete(sealed);
      return null;
    }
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

  /// The person has seen the code: the sealed copy goes. One that cannot
  /// be deleted is noted, and shown once more after the next unlock.
  Future<void> seen() => _delete(file);

  /// Deletes [sealed]; a failure is noted, never thrown.
  static Future<void> _delete(File sealed) async {
    try {
      if (sealed.existsSync()) await sealed.delete();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
    }
  }
}
