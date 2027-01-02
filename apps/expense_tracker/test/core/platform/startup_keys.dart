import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/messages/key_failures.dart'
    show codeProblem, describeUnlockFailure, lossOf;
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

const password = 'correct horse battery';

/// The host's stand-in for the phone's Keystore: what it wraps is kept in
/// memory and opens only for its context, as the real key does; the blob
/// on disk is a handle, never the secret.
final class FakeKeystore implements DeviceKeyWrapper {
  final _kept = <String, (List<int>, List<int>)>{};

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) async {
    final handle = 'sealed-${_kept.length}';
    _kept[handle] = (List.of(secret), List.of(context));
    return utf8.encode(handle);
  }

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async {
    final entry = _kept[utf8.decode(wrapped)];
    if (entry == null || !listEquals(entry.$2, context)) {
      throw StateError('not sealed here');
    }
    return entry.$1;
  }
}

/// The keys of a ledger at start: the sealed key without a password, the
/// recovery code, restoring and resetting;
/// run by startup_test.dart.
void startupKeyTests() {
  late Directory directory;
  late LedgerVault vault;
  late FakeKeystore keystore;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('startup-keys-');
    vault = LedgerVault(
      directory,
      codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
    );
    keystore = FakeKeystore();
  });
  tearDown(() => directory.deleteSync(recursive: true));

  Startup startup() => Startup(vault, quickKey: keystore);

  /// Every byte kept in [directory], to look for a secret in plain form.
  String everything() => [
    for (final f in directory.listSync(recursive: true))
      if (f is File) latin1.decode(f.readAsBytesSync()),
  ].join('\n');

  group('a ledger without a password', () {
    test('keeps its key sealed, never in plain form', () async {
      final first = startup();
      await first.setUpWithoutPassword();
      final secret = await first.quickSecret();
      first.lock();
      expect(File('${directory.path}/quick-open.key').existsSync(), isFalse);
      expect(File('${directory.path}/quick-open.sealed').existsSync(), isTrue);
      expect(everything(), isNot(contains(secret)));

      final again = startup();
      expect(again.passwordless, isTrue);
      await again.openQuietly();
      expect(again.state, isA<Ready>());
      again.lock();

      // Without the phone's key the sealed file opens nothing.
      final elsewhere = Startup(vault, quickKey: FakeKeystore());
      await expectLater(elsewhere.openQuietly(), throwsStateError);
    });

    test('a key kept in plain form by an earlier version is sealed at the '
        'first open, and the plain file overwritten and removed', () async {
      // As 0.22 left it: the ledger's password, in plain form beside it.
      const secret = 'eW91IHdvdWxkIG5vdCBndWVzcyB0aGlzIG9uZSBlaXRoZXI=';
      final (open, _) = await vault.create(secret);
      open.close();
      File('${directory.path}/recovery-given').writeAsStringSync('');
      final plain = File('${directory.path}/quick-open.key')
        ..writeAsStringSync(secret);

      final first = startup();
      expect(first.state, isA<Locked>());
      expect(first.passwordless, isTrue);
      await first.openQuietly();
      expect(first.state, isA<Ready>());
      first.lock();
      expect(plain.existsSync(), isFalse);
      expect(File('${directory.path}/quick-open.sealed').existsSync(), isTrue);
      expect(everything(), isNot(contains(secret)));

      // From then on it opens from the sealed key alone.
      final again = startup();
      expect(again.passwordless, isTrue);
      await again.openQuietly();
      expect(again.state, isA<Ready>());
      again.lock();
    });
  });

  group('the recovery code', () {
    test('opens the ledger without dropping the password, and asks for a '
        'new one', () async {
      final first = startup();
      final code = await first.setUp(password);
      first.lock();

      final recovered = startup();
      await recovered.unlockWithRecovery(code);
      expect(recovered.state, isA<Ready>());
      expect(recovered.needsNewPassword, isTrue);
      expect(recovered.passwordless, isFalse);
      expect(File('${directory.path}/quick-open.key').existsSync(), isFalse);
      expect(File('${directory.path}/quick-open.sealed').existsSync(), isFalse);
      // Not set yet: the old password still opens it.
      recovered.lock();
      final old = startup();
      await old.unlockWithPassword(password);
      expect(old.needsNewPassword, isFalse);
      old.lock();

      final again = startup();
      await again.unlockWithRecovery(code);
      await expectLater(
        again.setNewPassword('123456'),
        throwsA(const KeyringException(KeyringError.weakPassword)),
      );
      expect(again.needsNewPassword, isTrue);
      await again.setNewPassword('a brand new password');
      expect(again.needsNewPassword, isFalse);
      expect(again.passwordless, isFalse);
      again.lock();

      final after = startup();
      await expectLater(
        after.unlockWithPassword(password),
        throwsA(const KeyringException(KeyringError.wrongSecret)),
      );
      await after.unlockWithPassword('a brand new password');
      expect(after.state, isA<Ready>());
      after.lock();
    });

    test('opening without a password is only by an explicit choice', () async {
      final first = startup();
      final code = await first.setUp(password);
      first.lock();
      final recovered = startup();
      await recovered.unlockWithRecovery(code);
      await recovered.openWithoutPassword();
      expect(recovered.needsNewPassword, isFalse);
      expect(recovered.passwordless, isTrue);
      expect(File('${directory.path}/quick-open.key').existsSync(), isFalse);
      recovered.lock();
      final quiet = startup();
      await quiet.openQuietly();
      expect(quiet.state, isA<Ready>());
      quiet.lock();
    });

    test(
      'a backup passphrase opens the ledger where the code is asked',
      () async {
        final first = startup();
        await first.setUp(password);
        final open = (first.state as Ready).vault;
        await open.updateKeys(
          await open.keys.setPassphrase('etr1 green lanterns walk'),
        );
        final code = await first.newRecoveryCode(open);
        final backup = File('${directory.path}/of-it.etbk');
        await LedgerBackup.write(
          store: open.store,
          keys: open.keys,
          file: backup,
          backupId: 'b',
          createdAt: DateTime.utc(2026),
        );
        first.lock();
        // Starting as a code does, it is the passphrase all the same; the
        // code opens too.
        final header = await LedgerBackup.readHeader(backup);
        expect(await codeProblem(header, 'etr1 green lanterns walk'), isNull);
        final elsewhere = Directory('${directory.path}/elsewhere');
        final phone = Startup(LedgerVault(elsewhere, codec: vault.codec));
        await phone.restore(
          backup.path,
          'etr1 green lanterns walk',
          recovery: true,
        );
        phone.lock();
        final locked = startup();
        expect((locked.state as Locked).passphrase, isTrue);
        await locked.unlockWithRecovery('etr1 green lanterns walk');
        expect(locked.needsNewPassword, isTrue);
        locked.lock();
        await locked.unlockWithRecovery(code);
        locked.lock();
      },
    );
  });

  group('restoring a backup', () {
    late Directory source;
    late File backup;
    late String code;

    setUp(() async {
      source = Directory.systemTemp.createTempSync('startup-keys-source-');
      backup = File('${source.path}/backup.etbk');
      final from = Startup(
        LedgerVault(
          source,
          codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
        ),
        quickKey: keystore,
      );
      code = await from.setUp('the other password');
      final open = (from.state as Ready).vault;
      open.store.write((w) => w.put('entry', 'e1', '{"amount":1}'));
      for (var i = 2; i <= 40; i++) {
        open.store.write((w) => w.put('entry', 'e$i', '{"amount":$i}'));
      }
      final box = await FileBox.derive(open.keys, FileBox.receipts);
      final photo = File('${source.path}/r1.etr')
        ..writeAsBytesSync(await box.seal('r1.etr', utf8.encode('photo')));
      await LedgerBackup.write(
        store: open.store,
        keys: await open.keys.setPassphrase('a passphrase for backups'),
        file: backup,
        backupId: 'b1',
        createdAt: DateTime.utc(2026, 11, 3, 13, 3),
        files: {'r1.etr': photo},
        chunkSize: 10,
      );
      from.lock();
    });
    tearDown(() => source.deleteSync(recursive: true));

    test('a backup opens with its recovery code or passphrase, not the app '
        'password, then asks for a password here', () async {
      final phone = startup();
      await expectLater(
        phone.restore(backup.path, 'the other password'),
        throwsA(const KeyringException(KeyringError.wrongSecret)),
      );
      expect(phone.state, isA<NeedsSetup>());
      await phone.restore(backup.path, code, recovery: true);
      expect(phone.state, isA<Ready>());
      expect(phone.needsNewPassword, isTrue);
      final box = await FileBox.derive(
        (phone.state as Ready).vault.keys,
        FileBox.receipts,
      );
      final photo = File('${directory.path}/receipts/r1.etr');
      expect(
        utf8.decode(await box.open('r1.etr', photo.readAsBytesSync())),
        'photo',
      );
      await phone.setNewPassword('a password for this phone');
      phone.lock();
      final again = startup();
      await again.unlockWithPassword('a password for this phone');
      again.lock();
    });

    test('wrong backup passwords count toward the wait, as wrong unlocks '
        'do', () async {
      final phone = startup();
      for (var i = 0; i < 5; i++) {
        await expectLater(
          phone.restore(backup.path, 'not it $i'),
          throwsA(const KeyringException(KeyringError.wrongSecret)),
        );
      }
      expect(await phone.unlockWait(), greaterThan(Duration.zero));
      // The right one waits as well, without being tried.
      await expectLater(
        phone.restore(backup.path, 'a passphrase for backups'),
        throwsA(isA<UnlockDelayed>()),
      );
      expect(phone.state, isA<NeedsSetup>());
    });

    test('a restore goes on from above the revision the app layer knows '
        'delivered', () async {
      final phone = startup();
      // The backup holds a few writes, far below the 57 delivered: the
      // book restored stands at 57 + 1.
      await phone.restore(
        backup.path,
        'a passphrase for backups',
        revisionAtLeast: 57,
      );
      expect((phone.state as Ready).vault.store.revision, 58);
      phone.lock();
    });

    test('the backup passphrase restores it too', () async {
      final phone = startup();
      await phone.restore(backup.path, 'a passphrase for backups');
      expect(phone.needsNewPassword, isTrue);
      phone.lock();
    });

    test('a book made, restored or opened on new keys is another book; an '
        'unlock or a restore given up opens the same', () async {
      final phone = startup();
      expect(phone.bookChanges, 0);
      await phone.setUp(password);
      expect(phone.bookChanges, 1);
      phone.lock();
      await phone.unlockWithPassword(password);
      expect(phone.bookChanges, 1);
      await phone.resetKeys(password: password);
      expect(phone.bookChanges, 2);
      phone.lockToRestore();
      await phone.cancelRestore();
      expect(phone.bookChanges, 2);
      phone.lockToRestore();
      await phone.restore(backup.path, 'a passphrase for backups');
      expect(phone.bookChanges, 3);
      phone.lock();
    });

    test(
      'the app locking while a restore from settings works keeps its '
      'photos opening: they are sealed again under the backup\'s keys',
      () async {
        final phone = startup();
        final before = await phone.setUp(password);
        final open = (phone.state as Ready).vault;
        open.store.write((w) => w.put('entry', 'e1', '{"amount":1}'));
        // A backup without photos, then the keys reset: the photo taken
        // since is sealed under keys the backup does not know.
        final weekly = File('${source.path}/weekly.etbk');
        await LedgerBackup.write(
          store: open.store,
          keys: open.keys,
          file: weekly,
          backupId: 'w',
          createdAt: DateTime.utc(2026, 11, 1),
        );
        await phone.resetKeys(password: password);
        final now = (phone.state as Ready).vault;
        final sealed = await FileBox.derive(now.keys, FileBox.receipts);
        final r1 = File('${vault.receiptsDirectory.path}/r1.etr')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(await sealed.seal('r1.etr', utf8.encode('mine')));
        phone.lockToRestore();
        // 「立即」: the app is left while the password is worked out, and
        // the lock lets go of the keys held for the restore.
        final restoring = phone.restore(weekly.path, before, recovery: true);
        phone.lock();
        expect(phone.canResume, isFalse);
        await restoring;
        final restored = (phone.state as Ready).vault;
        final box = await FileBox.derive(restored.keys, FileBox.receipts);
        expect(
          utf8.decode(await box.open('r1.etr', r1.readAsBytesSync())),
          'mine',
        );
        phone.lock();
      },
    );

    /// Where each frame of the backup begins, the header's first, and
    /// where the last ends.
    List<int> frames() {
      final bytes = backup.readAsBytesSync();
      final at = [8];
      while (at.last < bytes.length) {
        final here = at.last;
        at.add(
          here + 4 + ByteData.sublistView(bytes, here, here + 4).getUint32(0),
        );
      }
      return at;
    }

    test('photos of a restore that fails stay as they were', () async {
      final phone = Startup(
        vault,
        quickKey: keystore,
        // Read whole, its photo staged, and then refused.
        checkRestored: (_, {partly = false}) =>
            throw const BackupException(BackupProblem.invalidContent),
      );
      await phone.setUp(password);
      phone.lock();
      final mine = File('${directory.path}/receipts/r1.etr')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('mine');
      await expectLater(
        phone.restore(backup.path, code, recovery: true),
        throwsA(isA<BackupException>()),
      );
      expect(mine.readAsStringSync(), 'mine');
      expect(
        Directory('${directory.path}/files.restore').existsSync(),
        isFalse,
      );
    });

    test('a backup cut short is refused in words, and the ledger here stays; '
        'asked for the rest, it is restored and says what was lost', () async {
      final phone = startup();
      await phone.setUp(password);
      phone.lock();
      final cut = File('${source.path}/cut.etbk')
        ..writeAsBytesSync(backup.readAsBytesSync().sublist(0, frames()[3]));
      final refused = await phone
          .restore(cut.path, code, recovery: true)
          .then<Object?>((_) => null, onError: (Object error) => error);
      expect(
        refused,
        isA<BackupException>().having(
          (e) => e.problem,
          'problem',
          BackupProblem.invalidFormat,
        ),
      );
      // What the restore form then says (a refused restore end
      // to end).
      expect(
        describeUnlockFailure(refused!, recovery: true),
        '這個檔案不是完整的備份，可能沒有下載完',
      );
      expect(phone.state, isA<Locked>());
      expect(phone.takeRestoreLoss(), isNull);

      await phone.restore(cut.path, code, recovery: true, salvage: true);
      expect((phone.state as Ready).vault.store.count, 20);
      final loss = phone.takeRestoreLoss()!;
      // How many photos it carried was told at its end, which is gone.
      expect((loss.rows, loss.files), (20, null));
      expect(lossOf(loss), '20 筆資料、收據照片讀不出來');
      // Told once.
      expect(phone.takeRestoreLoss(), isNull);
      phone.lock();
    });

    test('a backup whose photo is damaged is restored, and says so', () async {
      final bytes = backup.readAsBytesSync();
      backup.writeAsBytesSync(bytes.sublist(0, frames()[frames().length - 2]));
      final phone = startup();
      await phone.restore(backup.path, code, recovery: true);
      expect((phone.state as Ready).vault.store.count, 40);
      expect(lossOf(phone.takeRestoreLoss()!), '1 張收據照片讀不出來');
      phone.lock();
    });

    test('a damaged keyring in the header does not pass for a wrong code: '
        'the spare copy of the header opens', () async {
      // One letter of a wrapped key in the first header, which still
      // reads as one.
      final bytes = backup.readAsBytesSync();
      final header = latin1.decode(bytes.sublist(12, frames()[1]));
      const box = r'\"box\":\"';
      final at =
          12 + header.indexOf(box, header.indexOf('recovery')) + box.length + 5;
      bytes[at] = bytes[at] == 0x41 ? 0x42 : 0x41;
      backup.writeAsBytesSync(bytes);
      final phone = startup();
      await expectLater(
        phone.restore(backup.path, 'not it'),
        throwsA(const KeyringException(KeyringError.wrongSecret)),
      );
      // It opens: what is altered is refused, then the rest restored.
      await expectLater(
        phone.restore(backup.path, code, recovery: true),
        throwsA(isA<BackupException>()),
      );
      await phone.restore(backup.path, code, recovery: true, salvage: true);
      expect((phone.state as Ready).vault.store.count, 40);
      expect(phone.takeRestoreLoss(), isNull);
      phone.lock();
    });
  });

  group('resetting the keys', () {
    test(
      'a ledger with a password: new keys, the same records, a new code',
      () async {
        final first = startup();
        final code = await first.setUp(password);
        final oldKeyring = File('${directory.path}/keyring.json')
            .readAsStringSync();
        final before = (first.state as Ready).vault;
        before.store.write((w) => w.put('entry', 'e1', '{"amount":1}'));
        await expectLater(
          first.resetKeys(password: 'not it'),
          throwsA(const KeyringException(KeyringError.wrongSecret)),
        );
        await first.resetKeys(password: password);
        final after = (first.state as Ready).vault;
        expect(after, isNot(same(before)));
        expect(after.store.count, 1);
        expect(first.takeKeysReset(), isTrue);
        final newCode = first.takeRecoveryCode();
        expect(newCode, isNotNull);
        expect(newCode, isNot(code));
        first.lock();

        // The old keyring and password give a key that no longer opens it.
        final stale = await vault.codec.unlockWithPassword(
          Keyring.parse(oldKeyring),
          password,
        );
        expect(
          () => EncryptedDatabase.open(
            vault.databaseFile,
            StorageKey(stale.databaseKey),
          ),
          throwsA(const StorageUnavailable(StorageProblem.wrongKey)),
        );
        final again = startup();
        await again.unlockWithPassword(password);
        again.lock();
        final byCode = startup();
        await expectLater(
          byCode.unlockWithRecovery(code),
          throwsA(const KeyringException(KeyringError.wrongSecret)),
        );
        await byCode.unlockWithRecovery(newCode!);
        byCode.lock();
      },
    );

    test('a ledger without a password gets a new sealed key', () async {
      final first = startup();
      await first.setUpWithoutPassword();
      expect(first.bookChanges, 1);
      final oldSecret = await first.quickSecret();
      await first.resetKeys();
      expect(first.bookChanges, 2);
      expect(await first.quickSecret(), isNot(oldSecret));
      expect(
        File('${directory.path}/quick-open.sealed.next').existsSync(),
        isFalse,
      );
      first.lock();
      final again = startup();
      await again.openQuietly();
      expect(again.state, isA<Ready>());
      again.lock();
    });
  });

  test('ledgers kept before a restore are named and ordered by when their '
      'backups were taken, not the file\'s time', () async {
    final first = startup();
    await first.setUp(password);
    final open = (first.state as Ready).vault;
    final kept = first.folder.beforeRestore..createSync(recursive: true);
    for (final (name, at) in [
      ('brought-back-1.etbk', DateTime.utc(2026, 11, 15, 2, 31)),
      ('記帳本-20261101.etbk', DateTime.utc(2026, 11, 1)),
    ]) {
      await LedgerBackup.write(
        store: open.store,
        keys: open.keys,
        file: File('${kept.path}/$name'),
        backupId: name,
        createdAt: at,
      );
    }
    // A copy Android brought back keeps a time near 1970.
    File('${kept.path}/brought-back-1.etbk')
        .setLastModifiedSync(DateTime.utc(1970, 1, 22, 2, 31));
    final ledgers = await first.folder.keptLedgers();
    expect(
      [for (final (_, header) in ledgers) header!.createdAt],
      [DateTime.utc(2026, 11, 15, 2, 31), DateTime.utc(2026, 11, 1)],
    );
    first.lock();
  });
}
