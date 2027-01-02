import 'dart:io';

import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/features/backup/model/encrypted_backup_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const _password = 'correct horse battery';
const _passphrase = 'seven green lanterns walk';

/// Two changes of the keys asked for at once, as the settings may: each
/// keeps what the other changed, and a reset of the keys is never run into
/// by one of them.
void main() {
  // The strength the app ships with: a password takes long enough that
  // what is asked for meanwhile comes in between.
  final codec = KeyringCodec();
  late Directory directory;
  late Startup startup;
  late EncryptedBackupManager keys;

  setUp(() => directory = Directory.systemTemp.createTempSync('at-once-'));
  tearDown(() => directory.deleteSync(recursive: true));

  Startup started() => Startup(LedgerVault(directory, codec: codec));

  void holdKeys() =>
      keys = EncryptedBackupManager(startup, (startup.state as Ready).vault);

  Future<String> setUpBook() async {
    startup = started();
    final code = await startup.setUp(_password);
    startup.takeRecoveryCode();
    holdKeys();
    return code;
  }

  Keyring onDisk() =>
      Keyring.parse(File('${directory.path}/keyring.json').readAsStringSync());

  Future<bool> opens(Future<UnlockedKeyring> Function(Keyring) open) async {
    try {
      await open(onDisk());
      return true;
    } on KeyringException {
      return false;
    }
  }

  Future<bool> codeOpens(String code) =>
      opens((ring) => codec.unlockWithRecovery(ring, code));

  test('a new recovery code made while the backup passphrase is being set '
      'is the one that opens the ledger', () async {
    final first = await setUpBook();
    final set = keys.setBackupPassphrase(_passphrase);
    final shown = await keys.newRecoveryCode();
    await set;
    expect(await codeOpens(shown), isTrue);
    expect(await codeOpens(first), isFalse);
    expect(
      await opens((ring) => codec.unlockWithPassphrase(ring, _passphrase)),
      isTrue,
    );
    startup.lock();
  });

  test('a new recovery code made while the password is being changed is '
      'the one that opens the ledger', () async {
    final first = await setUpBook();
    final changed = keys.changePassword(_password, 'another long one');
    final shown = await keys.newRecoveryCode();
    await changed;
    expect(await codeOpens(shown), isTrue);
    expect(await codeOpens(first), isFalse);
    expect(
      await opens((ring) => codec.unlockWithPassword(ring, 'another long one')),
      isTrue,
    );
    startup.lock();
  });

  test('a password changed while the backup passphrase is being set, or '
      'taken away, stays changed', () async {
    await setUpBook();
    await Future.wait([
      keys.setBackupPassphrase(_passphrase),
      keys.changePassword(_password, 'another long one'),
    ]);
    expect(onDisk().hasPassphrase, isTrue);
    await Future.wait([
      keys.changePassword('another long one', 'a third long one'),
      keys.removeBackupPassphrase(),
    ]);
    expect(onDisk().hasPassphrase, isFalse);
    expect(
      await opens((ring) => codec.unlockWithPassword(ring, 'a third long one')),
      isTrue,
    );
    startup.lock();
  });

  for (final wait in [200, 600]) {
    test('the keys reset $wait ms after the backup passphrase is asked for: '
        'the ledger and its records are kept', () async {
      startup = started();
      await startup.setUpWithoutPassword();
      startup.takeRecoveryCode();
      holdKeys();
      (startup.state as Ready).vault.store.write((w) {
        for (var i = 0; i < 3000; i++) {
          w.put('entry', 'e$i', '{"note":"${'x' * 300}"}');
        }
      });
      // Whether it is set or refused, as the ledger it was asked of closes.
      final set = keys
          .setBackupPassphrase(_passphrase)
          .then((_) {}, onError: (Object _) {});
      await Future<void>.delayed(Duration(milliseconds: wait));
      await startup.resetKeys();
      await set;
      final code = startup.takeRecoveryCode()!;
      expect((startup.state as Ready).vault.store.count, 3000);
      startup.lock();

      final again = started();
      await again.unlockWithRecovery(code);
      expect((again.state as Ready).vault.store.count, 3000);
      again.lock();
    });
  }
}
