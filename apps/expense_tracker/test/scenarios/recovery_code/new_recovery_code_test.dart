import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/features/backup/model/encrypted_backup_manager.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart'
    show sealedBefore, sealedWith;
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart'
    show SqliteException, StorageProblem, StorageUnavailable;
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const _password = 'correct horse battery';

/// Every new recovery code, not only one of a reset of the keys, is kept
/// sealed until the person has seen it, and what is sealed is let go only
/// when it is proven of no use (review 141).
void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('new-code-'));
  tearDown(() => directory.deleteSync(recursive: true));

  LedgerVault vault() => LedgerVault(
    directory,
    codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
  );
  Startup startup() => Startup(vault());
  OpenVault openOf(Startup s) => (s.state as Ready).vault;
  EncryptedBackupManager keys(Startup s) =>
      EncryptedBackupManager(s, openOf(s));
  File unseen([String end = '']) =>
      File('${directory.path}/recovery-unseen$end');

  /// Whether [code] opens the ledger, tried by a new run of the app.
  Future<bool> opens(String code) async {
    final s = startup();
    try {
      await s.unlockWithRecovery(code);
      s.lock();
      return true;
    } on KeyringException {
      return false;
    }
  }

  /// A ledger with a password whose first code was seen.
  Future<(Startup, String)> ledger() async {
    final s = startup();
    final first = await s.setUp(_password);
    await s.recoverySeen(first);
    return (s, first);
  }

  group('a new code made in settings or for a backup (MED-1)', () {
    test('設定 › 新的救援碼, locked before it is seen: the next unlock shows '
        'it (probe P3)', () async {
      final (s, first) = await ledger();
      final code = await keys(s).newRecoveryCode();
      s.lock();
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), code);
      expect(s.takeKeysReset(), isFalse);
      s.lock();
      expect(await opens(code), isTrue);
      expect(await opens(first), isFalse);
    });

    test('put away while open, it is not shown again; after the lock began, '
        'it is', () async {
      final (s, _) = await ledger();
      final manager = keys(s);
      final code = await manager.newRecoveryCode();
      // The panel taken away by a lock: the code waits.
      await manager.lock();
      await manager.recoverySeen(code);
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), code);
      // 存好了 while this opening is open.
      final now = keys(s);
      final another = await now.newRecoveryCode();
      expect(another, isNot(code));
      await now.recoverySeen(another);
      expect(unseen().existsSync(), isFalse);
      s.lock();
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), isNull);
      s.lock();
    });

    test('an opening gone (locked, then opened again) does not put away the '
        'code of the next one', () async {
      final (s, _) = await ledger();
      final before = keys(s);
      s.lock();
      await s.unlockWithPassword(_password);
      final code = await keys(s).newRecoveryCode();
      await before.recoverySeen(code);
      expect(unseen().existsSync(), isTrue);
      s.lock();
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), code);
      s.lock();
    });

    test('the first password of a ledger without one: its code survives a '
        'lock before it is seen', () async {
      final s = startup();
      await s.setUpWithoutPassword();
      await s.recoverySeen(s.takeRecoveryCode()!);
      final manager = keys(s);
      await manager.setPassword(_password);
      final code = await manager.newRecoveryCode();
      s.lock();
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), code);
      s.lock();
      expect(await opens(code), isTrue);
    });

    test('a ledger without a password whose code was never given, linked '
        'to Drive or exported: the code made for it survives a lock during '
        'the sign-in', () async {
      final s = startup();
      await s.setUpWithoutPassword();
      await s.recoverySeen(s.takeRecoveryCode()!);
      // As one made by an earlier version, before the mark.
      File('${directory.path}/recovery-given').deleteSync();
      final manager = keys(s);
      expect(manager.recoveryGiven, isFalse);
      final code = await manager.newRecoveryCode();
      expect(manager.recoveryGiven, isTrue);
      s.lock();
      await s.openQuietly();
      expect(s.takeRecoveryCode(), code, reason: 'not a code made again');
      s.lock();
      expect(await opens(code), isTrue);
    });

    test('sealed for a change of the keyring that never took effect: let '
        'go, and a code not yet seen stays', () async {
      final s = startup();
      final first = await s.setUp(_password);
      final open = openOf(s);
      final rotated = await open.keys.rotateRecovery();
      final box = await FileBox.derive(rotated.unlocked, FileBox.recovery);
      unseen('.next').writeAsBytesSync(
        await box.seal(
          'recovery-unseen',
          utf8.encode(jsonEncode({'code': rotated.recoveryCode})),
        ),
      );
      s.lock();
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), first);
      expect(unseen('.next').existsSync(), isFalse);
      s.lock();
    });

    test('the change took effect but the sealed code could not take the '
        'place of the one before: the next unlock shows it', () async {
      final (s, _) = await ledger();
      // Nothing can be renamed over a folder.
      Directory('${unseen().path}/x').createSync(recursive: true);
      final code = await keys(s).newRecoveryCode();
      expect(unseen('.next').existsSync(), isTrue);
      s.lock();
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), code);
      s.lock();
    });
  });

  group('a step after the keys changed fails (LOW-1)', () {
    test(
      'with a lock asked for: nothing is thrown, the ledger locks on the '
      'new keys and opens again; the reset is not said undone (P1)',
      () async {
        final (s, first) = await ledger();
        // The mark that the code was given cannot be written.
        Directory('${directory.path}/recovery-given/x')
            .createSync(recursive: true);
        final resetting = s.resetKeys(password: _password);
        s.lock();
        await resetting;
        expect(s.state, isA<Locked>());
        await s.unlockWithPassword(_password);
        expect(s.takeResetUndone(), isFalse);
        final code = s.takeRecoveryCode();
        expect(code, isNotNull);
        expect(s.takeKeysReset(), isTrue);
        s.lock();
        Directory('${directory.path}/recovery-given')
            .deleteSync(recursive: true);
        expect(await opens(code!), isTrue);
        expect(await opens(first), isFalse);
      },
    );

    test('with none: the ledger is open on the new keys and can be used '
        '(P1b)', () async {
      final (s, _) = await ledger();
      Directory('${directory.path}/recovery-given/x')
          .createSync(recursive: true);
      await s.resetKeys(password: _password);
      final open = openOf(s);
      expect(open.store.isOpen, isTrue);
      expect(open.store.count, 0);
      expect(s.takeRecoveryCode(), isNotNull);
      s.lock();
    });
  });

  test('a code not yet seen outlives a reset that fails after the new code '
      'is sealed (LOW-2, P2)', () async {
    final (s, _) = await ledger();
    await s.resetKeys(password: _password);
    final a = s.takeRecoveryCode()!;
    // Not seen. A second reset fails once its code is sealed.
    final staging = Directory('${directory.path}/ledger.db.restore');
    File('${staging.path}/x').createSync(recursive: true);
    await expectLater(
      s.resetKeys(password: _password),
      throwsA(isA<SqliteException>()),
    );
    staging.deleteSync(recursive: true);
    s.lock();
    await s.unlockWithPassword(_password);
    expect(s.takeRecoveryCode(), a);
    expect(s.takeKeysReset(), isTrue);
    s.lock();
    expect(await opens(a), isTrue);
  });

  group('what is sealed goes only when proven of no use (LOW-3)', () {
    test('one that cannot be read now stays for the next unlock', () async {
      final s = startup();
      final first = await s.setUp(_password);
      s.lock();
      // A new run of the app, its files made in the zone.
      final faulty = startup();
      await _faulty(
        unseen().path,
        read: StateError('out of memory'),
        () => faulty.unlockWithPassword(_password),
      );
      expect(faulty.state, isA<Ready>());
      expect(faulty.takeRecoveryCode(), isNull);
      expect(unseen().existsSync(), isTrue);
      faulty.lock();
      final later = startup();
      await later.unlockWithPassword(_password);
      expect(later.takeRecoveryCode(), first);
      later.lock();
    });

    test(
      'one of no use that cannot be deleted leaves the unlock whole',
      () async {
        final (s, _) = await ledger();
        final open = openOf(s);
        final other = await open.keys.rotateRecovery();
        final box = await FileBox.derive(open.keys, FileBox.recovery);
        unseen().writeAsBytesSync(
          await box.seal(
            'recovery-unseen',
            utf8.encode(jsonEncode({'code': other.recoveryCode})),
          ),
        );
        s.lock();
        final faulty = startup();
        await _faulty(
          unseen().path,
          delete: const FileSystemException('read-only'),
          () => faulty.unlockWithPassword(_password),
        );
        expect(faulty.state, isA<Ready>());
        expect(faulty.takeRecoveryCode(), isNull);
        faulty.lock();
        // Let go once it can be.
        final later = startup();
        await later.unlockWithPassword(_password);
        expect(unseen().existsSync(), isFalse);
        later.lock();
      },
    );
  });

  group('the code not yet seen after other openings (LOW-5)', () {
    test('a restore of a backup of the same keys shows it', () async {
      final s = startup();
      final first = await s.setUp(_password);
      expect(s.takeRecoveryCode(), first);
      final backup = await keys(s).backUp();
      s.lockToRestore();
      await s.restore(backup, first, recovery: true);
      expect(s.takeRecoveryCode(), first);
      s.lock();
    });

    test('the book made again from its journal shows it', () async {
      final s = startup();
      final first = await s.setUp(_password);
      expect(s.takeRecoveryCode(), first);
      expect(
        await s.journalDamaged(
          const StorageUnavailable(StorageProblem.damaged),
        ),
        isTrue,
      );
      expect(s.takeRecoveryCode(), first);
      s.lock();
    });
  });

  test('a backup is told sealed with the keys of now by its epoch: the '
      'outbox keeps one written since a reset (LOW-5)', () async {
    final (s, _) = await ledger();
    const head = EncryptedBackupManager.head;
    Future<bool> sealed(int epoch, File file) =>
        sealedWith(head, epoch, file, step: 'test');
    final manager = keys(s);
    final before = File(await manager.backUp());
    final epoch = manager.backupEpoch;
    expect(await sealed(epoch, before), isTrue);
    await s.resetKeys(password: _password);
    final after = keys(s);
    expect(after.backupEpoch, isNot(epoch));
    expect(await sealed(after.backupEpoch, before), isFalse);
    expect(await sealed(after.backupEpoch, File(await after.backUp())), isTrue);
    expect(await sealed(epoch, File('${directory.path}/none')), isFalse);
    s.lock();
    // The one rule of the outbox, the folder and Drive (review 143 LOW-7).
    expect(sealedBefore(null, 2), isTrue);
    expect(sealedBefore(1, 2), isTrue);
    expect(sealedBefore(2, 2), isFalse);
    expect(sealedBefore(3, 2), isFalse);
  });

  test('a seal cut short is taken away at the next unlock (LOW-7), of an '
      'earlier version or named on its own (review 143 LOW-2)', () async {
    final (s, _) = await ledger();
    unseen('.part').writeAsBytesSync([1, 2, 3]);
    unseen('.5f3a.part').writeAsBytesSync([1, 2, 3]);
    s.lock();
    await s.unlockWithPassword(_password);
    expect(unseen('.part').existsSync(), isFalse);
    expect(unseen('.5f3a.part').existsSync(), isFalse);
    s.lock();
  });

  group('one change of the code at a time (review 143)', () {
    test('存好了 for a reset\'s code R after 新的救援碼 C was made: C stays '
        'sealed and is shown at the next unlock (LOW-2, probe Q7)', () async {
      final (s, _) = await ledger();
      await s.resetKeys(password: _password);
      final r = s.takeRecoveryCode()!; // OpenedLedger.initState
      final c = await keys(s).newRecoveryCode();
      await s.recoverySeen(r); // R's panel put away, still open
      s.lock(); // C's panel taken away by a lock
      await s.unlockWithPassword(_password);
      expect(s.takeRecoveryCode(), c);
      await s.recoverySeen(c);
      s.lock();
      expect(unseen().existsSync(), isFalse);
      expect(await opens(c), isTrue);
    });

    test(
      'two new codes asked for at once (a double tap): both are made in '
      'turn, the one sealed is the one that opens (LOW-2, probe Q5b)',
      () async {
        final (s, _) = await ledger();
        final m = keys(s);
        final codes = await Future.wait([
          m.newRecoveryCode(),
          m.newRecoveryCode(),
        ]);
        s.lock();
        await s.unlockWithPassword(_password);
        expect(s.takeRecoveryCode(), codes.last);
        s.lock();
        expect(await opens(codes.last), isTrue);
        expect(await opens(codes.first), isFalse);
        expect(
          directory.listSync().where((f) => f.path.endsWith('.part')),
          isEmpty,
        );
      },
    );

    test('a ledger without a password whose mark failed after a reset: the '
        'next start gives the reset\'s code, as a reset, not a new one '
        '(LOW-3, probe Q6)', () async {
      final s = startup();
      await s.setUpWithoutPassword();
      await s.recoverySeen(s.takeRecoveryCode()!);
      final given = File('${directory.path}/recovery-given')..deleteSync();
      Directory('${given.path}/x').createSync(recursive: true);
      await s.resetKeys();
      final r = s.takeRecoveryCode()!;
      s.lock(); // the app gone before the code was put away
      Directory(given.path).deleteSync(recursive: true);
      final again = startup();
      await again.openQuietly();
      expect(again.takeRecoveryCode(), r);
      expect(again.takeKeysReset(), isTrue);
      expect(again.keysResetAt, isNotNull);
      expect(given.existsSync(), isTrue);
      again.lock();
      expect(await opens(r), isTrue);
    });

    test('the code changed but its mark could not be written: the new code '
        'is given, not an error that says it stayed (LOW-4)', () async {
      final (s, first) = await ledger();
      final given = Directory('${directory.path}/recovery-given');
      Directory('${given.path}/x').createSync(recursive: true);
      final code = await keys(s).newRecoveryCode();
      s.lock();
      given.deleteSync(recursive: true);
      expect(await opens(code), isTrue);
      expect(await opens(first), isFalse);
    });
  });
}

/// Runs [body] with the file at [path] failing: its reads throw [read],
/// its deletes [delete]. Every other file is the real one.
Future<T> _faulty<T>(
  String path,
  Future<T> Function() body, {
  Object? read,
  Object? delete,
}) => IOOverrides.runZoned(
  body,
  createFile: (p) {
    final real = Zone.root.run(() => File(p));
    return p == path ? _FaultyFile(real, read: read, delete: delete) : real;
  },
);

final class _FaultyFile implements File {
  _FaultyFile(this._real, {this._read, this._delete});

  final File _real;
  final Object? _read;
  final Object? _delete;

  @override
  String get path => _real.path;

  @override
  bool existsSync() => _real.existsSync();

  @override
  Future<bool> exists() => _real.exists();

  @override
  Uint8List readAsBytesSync() {
    if (_read case final error?) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return _real.readAsBytesSync();
  }

  @override
  Future<Uint8List> readAsBytes() async => readAsBytesSync();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    if (_delete case final error?) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
    return _real.delete(recursive: recursive);
  }

  @override
  Future<File> rename(String newPath) => _real.rename(newPath);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
