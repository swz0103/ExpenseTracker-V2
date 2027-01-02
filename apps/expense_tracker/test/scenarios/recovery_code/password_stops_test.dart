import 'dart:io';

import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/features/backup/model/encrypted_backup_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

import '../../core/platform/startup_keys.dart' show FakeKeystore;

const _password = 'correct horse battery';

/// The phone's Keystore with its key gone, or too busy to answer.
final class _NoKeystore implements DeviceKeyWrapper {
  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) =>
      throw StateError('no key');

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) =>
      throw StateError('no key');
}

/// A password set for a ledger without one, or given up again, with the
/// app stopped at any write of it: the ledger opens, by what it should and
/// by its recovery code, and is known for what it is from then on.
void main() {
  late Directory directory;
  late FakeKeystore keystore;
  late FakeKeystore finger;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('password-stops-');
    keystore = FakeKeystore();
    finger = FakeKeystore();
  });
  tearDown(() => directory.deleteSync(recursive: true));

  Startup startup({DeviceKeyWrapper? quickKey, bool device = false}) => Startup(
    LedgerVault(
      directory,
      codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
    ),
    quickKey: quickKey ?? keystore,
    device: device ? DeviceUnlock('phone', finger) : null,
  );

  OpenVault open(Startup s) => (s.state as Ready).vault;
  File at(String name) => File('${directory.path}/$name');
  String keyring() => at('keyring.json').readAsStringSync();

  /// Puts in the ledger's folder the [files] given, by name, and lets go of
  /// those given as null.
  void lay(Map<String, List<int>?> files) {
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      if (bytes != null) {
        at(name).writeAsBytesSync(bytes);
      } else if (at(name).existsSync()) {
        at(name).deleteSync();
      }
    }
  }

  /// Opens the ledger as the app does at a start: by itself when it has no
  /// password, with [_password] when it has one or that fails. What it was
  /// opened by.
  Future<String> start(Startup s) async {
    if (s.passwordless) {
      try {
        await s.openQuietly();
        return 'itself';
      } on KeyringException catch (error) {
        expect(error.error, KeyringError.wrongSecret);
      }
    }
    await s.unlockWithPassword(_password);
    return 'the password';
  }

  group('a first password set, the app stopped', () {
    // The ledger without a password, then with it: the files of each.
    late String code;
    late List<int> before;
    late List<int> after;
    late List<int> sealed;
    setUp(() async {
      final s = startup();
      await s.setUpWithoutPassword();
      code = s.takeRecoveryCode()!;
      await s.recoverySeen(code);
      before = at('keyring.json').readAsBytesSync();
      sealed = at('quick-open.sealed').readAsBytesSync();
      await EncryptedBackupManager(s, open(s)).setPassword(_password);
      after = at('keyring.json').readAsBytesSync();
      expect(s.passwordless, isFalse);
      s.lock();
    });

    for (final (moment, by) in [
      ('as the new keyring is written', 'itself'),
      ('before it is named', 'the password'),
      ('before the kept key goes', 'the password'),
      ('after', 'the password'),
    ]) {
      void stopped() => lay(switch (moment) {
        'as the new keyring is written' => {
          'keyring.json': before,
          'keyring.json.new': after.sublist(0, 300),
          'quick-open.sealed': sealed,
        },
        'before it is named' => {
          'keyring.json': before,
          'keyring.json.new': after,
          'quick-open.sealed': sealed,
        },
        'before the kept key goes' => {'quick-open.sealed': sealed},
        _ => const {},
      });

      test('$moment: opened by $by, and locks from then on only with '
          'a password', () async {
        stopped();
        final s = startup();
        expect(await start(s), by);
        expect(s.passwordless, by == 'itself');
        expect(s.needsNewPassword, isFalse);
        // And the password is set, or changed, as it should be.
        final keys = EncryptedBackupManager(s, open(s));
        expect(keys.hasPassword, by != 'itself');
        const next = 'another long one';
        await (keys.hasPassword
            ? keys.changePassword(_password, next)
            : keys.setPassword(next));
        s.lock();
        final again = startup();
        expect(again.passwordless, isFalse);
        await again.unlockWithPassword(next);
        again.lock();
      });

      test('$moment: the recovery code opens it, and a password is '
          'set', () async {
        stopped();
        final s = startup();
        await s.unlockWithRecovery(code);
        expect(s.passwordless, by == 'itself');
        expect(s.needsNewPassword, isTrue);
        await s.setNewPassword('another long one');
        expect(s.passwordless, isFalse);
        s.lock();
        final again = startup();
        await again.unlockWithPassword('another long one');
        again.lock();
      });
    }

    test('before the kept key goes, the Keystore not answering: the '
        'password opens it, and it has one from then on', () async {
      lay({'quick-open.sealed': sealed});
      final s = startup(quickKey: _NoKeystore());
      await expectLater(s.openQuietly(), throwsStateError);
      await s.unlockWithPassword(_password);
      expect(s.passwordless, isFalse);
      s.lock();
      expect(startup().passwordless, isFalse);
    });
  });

  test('a ledger without a password whose Keystore does not answer once: '
      'opened with the recovery code, its key is kept and opens it the next '
      'time', () async {
    final s = startup();
    await s.setUpWithoutPassword();
    final code = s.takeRecoveryCode()!;
    s.lock();
    final busy = startup(quickKey: _NoKeystore());
    await expectLater(busy.openQuietly(), throwsStateError);
    await busy.unlockWithRecovery(code);
    expect(busy.passwordless, isTrue);
    busy.lock();
    final again = startup();
    await again.openQuietly();
    expect(again.needsNewPassword, isFalse);
    again.lock();
  });

  group('the password given up, the app stopped', () {
    late String code;
    late List<int> before;
    late List<int> after;
    late List<int> sealed;
    setUp(() async {
      final s = startup(device: true);
      await s.setUp(_password);
      code = s.takeRecoveryCode()!;
      await s.recoverySeen(code);
      s.lock();
      before = at('keyring.json').readAsBytesSync();
      final recovered = startup(device: true);
      await recovered.unlockWithRecovery(code);
      await recovered.openWithoutPassword();
      after = at('keyring.json').readAsBytesSync();
      sealed = at('quick-open.sealed').readAsBytesSync();
      recovered.lock();
    });

    for (final (moment, by) in [
      ('before the new keyring is written', 'the password'),
      ('before it is named', 'itself'),
      ('before the kept key is named', 'itself'),
      ('after', 'itself'),
    ]) {
      void stopped() => lay(switch (moment) {
        'before the new keyring is written' => {
          'keyring.json': before,
          'quick-open.sealed': null,
          'quick-open.sealed.new': sealed,
        },
        'before it is named' => {
          'keyring.json': before,
          'keyring.json.new': after,
          'quick-open.sealed': null,
          'quick-open.sealed.new': sealed,
        },
        'before the kept key is named' => {
          'quick-open.sealed': null,
          'quick-open.sealed.new': sealed,
        },
        _ => const {},
      });

      test('$moment: opened by $by, and is known for it', () async {
        stopped();
        final s = startup();
        expect(await start(s), by);
        expect(s.passwordless, by == 'itself');
        s.lock();
        final again = startup();
        expect(again.passwordless, by == 'itself');
        expect(await start(again), by);
        again.lock();
      });

      test('$moment: the fingerprint and the recovery code open it, and it '
          'is known for what it is', () async {
        stopped();
        final s = startup(device: true);
        expect(await s.unlockWithDevice(), DeviceAnswer.opened);
        expect(s.passwordless, by == 'itself');
        s.lock();
        await s.unlockWithRecovery(code);
        expect(s.passwordless, by == 'itself');
        s.lock();
        expect(await start(s), by);
        s.lock();
      });
    }
  });

  test('restored with the recovery code and locked before a password is '
      'set, it is asked for again, however the ledger is opened', () async {
    final from = startup();
    final code = await from.setUp(_password);
    final path = await EncryptedBackupManager(from, open(from)).backUp();
    from.lock();
    final backup = File('${directory.parent.path}/${directory.hashCode}.etbk');
    addTearDown(backup.deleteSync);
    File(path).copySync(backup.path);
    for (final file in directory.listSync()) {
      file.deleteSync(recursive: true);
    }

    final s = startup(device: true);
    await s.restore(backup.path, code, recovery: true);
    expect(s.needsNewPassword, isTrue);
    expect(s.deviceEnrolled, isTrue);
    s.lock();
    expect(await s.unlockWithDevice(), DeviceAnswer.opened);
    expect(s.needsNewPassword, isTrue);
    s.lock();
    // And at the next start of the app.
    final later = startup(device: true);
    expect(await later.unlockWithDevice(), DeviceAnswer.opened);
    expect(later.needsNewPassword, isTrue);
    final bare = keyring();
    await later.setNewPassword(_password);
    expect(keyring(), isNot(bare));
    expect(later.needsNewPassword, isFalse);
    later.lock();
    expect(await later.unlockWithDevice(), DeviceAnswer.opened);
    expect(later.needsNewPassword, isFalse);
    later.lock();
    await later.unlockWithPassword(_password);
    later.lock();
  });
}
