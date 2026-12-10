import 'dart:convert';
import 'dart:io';

import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart' show OpenVault;

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import '../formatting/json_fields.dart';

/// A new recovery code of the ledger (one made with it, after a reset of
/// the keys, or in place of one never shown) until the person has seen
/// it ([seen]). The old code no longer opens the ledger once it is made,
/// so it is never only in memory: it is sealed beside the ledger under
/// the keys it opens ([FileBox.recovery]), never in plain form, and a
/// lock before it is shown (the app left at 立即 while the keys were
/// reset) lets go of it in memory only; the next unlock shows it again,
/// as a reset still (review 135 MED-1).
final class UnseenRecovery {
  UnseenRecovery(Directory directory)
    : file = File('${directory.path}/recovery-unseen');

  /// The sealed code, with when the keys were reset for it.
  final File file;

  static const _name = 'recovery-unseen';

  String? _code;
  var _reset = false;
  DateTime? _resetAt;

  /// Seals [code] beside the ledger under [keys], written in full before
  /// it is named; [resetAt] when it comes with new keys. Not yet held:
  /// that is [hold], once [keys] are the ledger's.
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
    final part = File('${file.path}.part');
    await part.writeAsBytes(
      await box.seal(_name, utf8.encode(body)),
      flush: true,
    );
    await part.rename(file.path);
  }

  /// [seal]s [code] under the keys of [open] and holds it.
  Future<void> keep(OpenVault open, String code) async {
    await seal(open.keys, code);
    hold(code);
  }

  /// Holds [code] for the screens to take ([take]).
  void hold(String code, {DateTime? resetAt}) {
    _code = code;
    _reset = resetAt != null;
    if (resetAt != null) _resetAt = resetAt;
  }

  /// After an unlock: the code sealed and not yet seen is held again. One
  /// that the ledger's keys do not open, or that no longer opens them (a
  /// reset that never finished), is let go.
  Future<void> reopen(OpenVault open, KeyringCodec codec) async {
    if (_code != null || !file.existsSync()) return;
    try {
      final box = await FileBox.derive(open.keys, FileBox.recovery);
      final kept = JsonFields.decode(
        utf8.decode(await box.open(_name, file.readAsBytesSync())),
      );
      final code = kept.need<String>('code');
      await codec.unlockWithRecovery(open.keys.keyring, code);
      final at = kept.text('resetAt');
      hold(code, resetAt: at == null ? null : DateTime.parse(at).toLocal());
    } on FileSystemException catch (error, stack) {
      // Kept for the next unlock.
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
      await _forget();
    }
  }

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
  Future<void> seen() async {
    try {
      await _forget();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.recoveryUnseen, error, stack);
    }
  }

  Future<void> _forget() async {
    if (file.existsSync()) await file.delete();
  }
}
