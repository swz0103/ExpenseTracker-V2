import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/messages/key_failures.dart'
    show backupIsOlder;
import 'package:expense_tracker/src/features/backup/model/backup_manager.dart';
import 'package:expense_tracker/src/features/backup/model/encrypted_backup_manager.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

/// Backups, restore and keys of the encrypted ledger, as the settings
/// and lock screens use them.
void main() {
  const password = 'correct horse battery';
  const changed = 'another long passphrase';
  final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 3, 4)));
  final directories = <Directory>[];

  tearDown(() {
    for (final d in directories) {
      d.deleteSync(recursive: true);
    }
    directories.clear();
  });

  Startup startupIn(String name) {
    final directory = Directory.systemTemp.createTempSync(
      'backupManager-$name-',
    );
    directories.add(directory);
    return Startup(
      LedgerVault(
        directory,
        codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
      ),
      check: SqlLedgerDataSource.check,
    );
  }

  OpenVault vaultOf(Startup startup) => switch (startup.state) {
    Ready(:final vault) => vault,
    _ => throw StateError('Not open'),
  };

  test('the copy for Android\'s backup is written again after a reset of '
      'the keys, the ledger unchanged', () async {
    final startup = startupIn('cloud-reset');
    await startup.setUp(password);
    final before = EncryptedBackupManager(startup, vaultOf(startup));
    // One counted write: revision 1. The re-keyed copy goes on from it,
    // the reset counted as a change: revision 2.
    vaultOf(startup).store.write((w) => w.setMeta('note', 1));
    expect(before.revision, 1);
    expect(await before.keepCloudCopy(), isTrue);
    expect(await before.keepCloudCopy(), isFalse, reason: 'nothing changed');
    final revision = before.revision;
    await startup.resetKeys(password: password);
    final after = EncryptedBackupManager(startup, vaultOf(startup));
    // The cloud copy is of revision 1, sealed with epoch 1; the ledger
    // now stands at 2 and backups use epoch 2.
    expect(after.revision, revision + 1);
    expect(revision, 1);
    expect(await after.keepCloudCopy(), isTrue);
    expect(
      (await LedgerBackup.readHeader(startup.folder.cloudCopy)).backupEpoch,
      2,
    );
    expect(await after.keepCloudCopy(), isFalse);
    vaultOf(startup).close();
  });

  test('a backup taken before a reset is older than the ledger after it, '
      'however few changes came before', () async {
    final startup = startupIn('older-after-reset');
    await startup.setUp(password);
    for (var i = 0; i < 5; i++) {
      vaultOf(startup).store.write((w) => w.setMeta('note', i));
    }
    final before = EncryptedBackupManager(startup, vaultOf(startup));
    // Five counted writes: revision 5.
    expect(before.revision, 5);
    final taken = await LedgerBackup.readHeader(File(await before.backUp()));
    expect(taken.revision, 5);
    await startup.resetKeys(password: password);
    final after = EncryptedBackupManager(startup, vaultOf(startup));
    // 5 and the reset: 6. Restarted at 1, the backup of 5 passed for a
    // newer one.
    expect(after.revision, 6);
    expect(await after.keepCloudCopy(), isTrue);
    final current = await LedgerBackup.readHeader(startup.folder.cloudCopy);
    expect(current.revision, 6);
    expect(backupIsOlder(taken, current), isTrue);
    vaultOf(startup).close();
  });

  test('a restored book stands one past the higher of the ledger it '
      'replaces and the backup, so a new backup is due', () async {
    final startup = startupIn('restore-revision');
    final code = await startup.setUp(password);
    final before = EncryptedBackupManager(startup, vaultOf(startup));
    for (var i = 0; i < 2; i++) {
      vaultOf(startup).store.write((w) => w.setMeta('note', i));
    }
    // Two counted writes: revision 2.
    final path = await before.backUp();
    final taken = await LedgerBackup.readHeader(File(path));
    expect(taken.revision, 2);
    for (var i = 0; i < 5; i++) {
      vaultOf(startup).store.write((w) => w.setMeta('note', i));
    }
    // Five more: 7, kept before the restore from settings.
    expect(before.revision, 7);
    await before.restoreAnother();
    expect(startup.replacedLedger!.revision, 7);
    await startup.restore(path, code, recovery: true);
    final after = EncryptedBackupManager(startup, vaultOf(startup));
    // max(7, 2) + 1 = 8: neither the ledger replaced (7) nor the backup
    // restored (2) passes for the book now.
    expect(after.revision, 8);
    final now = await LedgerBackup.readHeader(File(await after.backUp()));
    expect(now.revision, 8);
    expect(backupIsOlder(taken, now), isTrue);
    vaultOf(startup).close();

    // On a phone with no ledger and nothing kept: the backup's 2, plus 1.
    final other = startupIn('restore-revision-new');
    await other.restore(path, code, recovery: true);
    expect(EncryptedBackupManager(other, vaultOf(other)).revision, 3);
    vaultOf(other).close();
  });

  test('a copy kept before an upgrade is offered to restore, the last two '
      'kept', () async {
    final startup = startupIn('upgrade');
    await startup.setUp(password);
    final backupManager = EncryptedBackupManager(startup, vaultOf(startup));
    final kept = [
      for (var i = 0; i < 3; i++) await backupManager.keepBeforeUpgrade(),
    ];
    expect(kept.first.existsSync(), isFalse);
    expect(kept.skip(1).every((f) => f.existsSync()), isTrue);
    expect(kept.last.uri.pathSegments.last, startsWith('before-upgrade-'));
    expect(startup.folder.keptBeforeRestore().map((f) => f.path).toSet(), {
      kept[1].path,
      kept[2].path,
    });
    vaultOf(startup).close();
  });

  test('the app\'s own weekly backup taken while the clock was a '
      'year on does not stop the next ones once the clock is put right, '
      'and the newest five are kept', () async {
    final startup = startupIn('own-clock');
    await startup.setUp(password);
    final store = vaultOf(startup).store;
    final manager = EncryptedBackupManager(startup, vaultOf(startup));
    addTearDown(AppClock.reset);
    void at(DateTime time) => AppClock.use(FixedClock(UtcInstant(time)));
    var change = 0;
    void edit() => store.write((w) => w.setMeta('note', ++change));
    at(DateTime.utc(2027, 10, 3, 4));
    edit();
    final ahead = await manager.backUpIfDue();
    expect(ahead, isNotNull);
    // Put right: due at once, though the ledger did not change.
    final right = DateTime.utc(2026, 10, 3, 4);
    at(right);
    // What shows the count is told once one is written
    // (and those let go are gone), never when none was due.
    var told = 0;
    manager.ownBackupsChanged.addListener(() => told++);
    final first = await manager.backUpIfDue();
    expect(first, isNotNull);
    expect(told, 1);
    expect(await manager.backUpIfDue(), isNull, reason: 'one a week');
    expect(told, 1);
    // Each week after, once changed.
    final written = <String>[first!];
    for (var week = 1; week <= 9; week++) {
      at(right.add(Duration(days: 7 * week)));
      expect(await manager.backUpIfDue(), isNull, reason: 'unchanged');
      edit();
      written.add((await manager.backUpIfDue())!);
    }
    final kept = Directory('${startup.directory.path}/backups')
        .listSync()
        .map((f) => f.path)
        .toSet();
    // The one taken a year on is the oldest, whatever its name says.
    expect(kept, written.reversed.take(5).toSet());
    // The settings say how many, and how big.
    final own = (await manager.ownBackups())!;
    expect(own.count, kept.length);
    expect(own.bytes, kept.fold<int>(0, (n, p) => n + File(p).lengthSync()));
    vaultOf(startup).close();
  });

  test('another book\'s backups left in the app\'s folder stay, take none '
      'of the five, and hold back none of this book\'s', () async {
    final other = startupIn('own-other');
    await other.setUp(password);
    final foreign = (await EncryptedBackupManager(
      other,
      vaultOf(other),
    ).backUpIfDue())!;
    vaultOf(other).close();
    final startup = startupIn('own-this');
    await startup.setUp(password);
    final folder = Directory('${startup.directory.path}/backups')..createSync();
    final left = {
      for (var i = 0; i < 7; i++)
        File(foreign).copySync('${folder.path}/記帳本-2026090$i.etbk').path,
    };
    final store = vaultOf(startup).store;
    final manager = EncryptedBackupManager(startup, vaultOf(startup));
    final own = <String>[];
    for (var change = 0; change < 7; change++) {
      // The first is due at once: what is there is no backup of this book.
      own.add((await manager.backUpIfDue(every: Duration.zero))!);
      store.write((w) => w.setMeta('note', change));
    }
    expect(
      {for (final f in folder.listSync()) f.path},
      {...left, ...own.reversed.take(5)},
    );
    vaultOf(startup).close();
  });

  test('a backup that does not read through to its end lets none '
      'go and is taken away', () async {
    final startup = startupIn('own-verify');
    await startup.setUp(password);
    final store = vaultOf(startup).store;
    final manager = EncryptedBackupManager(startup, vaultOf(startup));
    addTearDown(AppClock.reset);
    final start = DateTime.utc(2026, 10, 3, 4);
    AppClock.use(FixedClock(UtcInstant(start)));
    store.write((w) => w.setMeta('note', 1));
    final first = (await manager.backUpIfDue())!;
    AppClock.use(FixedClock(UtcInstant(start.add(const Duration(days: 7)))));
    store.write((w) => w.setMeta('note', 2));
    // Every backup written is cut short of its end, as a write the disk
    // did not keep whole.
    final cut = await IOOverrides.runZoned(
      () => manager.backUpIfDue(),
      createFile: (path) => path.endsWith('.part') ? _Cut(path) : _plain(path),
    ).then<Object?>((v) => v, onError: (Object e) => e);
    expect(cut, isA<BackupException>());
    final kept = Directory('${startup.directory.path}/backups').listSync();
    expect([for (final f in kept) f.path], [first]);
    vaultOf(startup).close();
  });

  test('a backup restores on another device', () async {
    final first = startupIn('first');
    final code = await first.setUp(password);
    expect(first.takeRecoveryCode(), isNotNull);
    expect(first.takeRecoveryCode(), isNull);
    final dataSource = SqlLedgerDataSource(vaultOf(first).store, clock: clock);
    final ledger = await dataSource.load();
    final cash = Account(
      ledger.newId(),
      '錢包',
      AccountKind.cash,
      1000,
      icon: 'safe',
    );
    ledger.accountCommands.addAccount(cash);
    await ledger.settled;
    ledger.entryCommands.add(
      Entry(
        id: ledger.newId(),
        date: DateTime.utc(2026, 10, 2),
        type: EntryType.expense,
        amount: 120,
        account: cash.id,
        category: '飲食日常',
      ),
    );
    await ledger.settled;
    expect(ledger.problem.value, isNull);
    final backupManager = EncryptedBackupManager(first, vaultOf(first));
    final path = await backupManager.backUp();
    expect(path, startsWith('${first.directory.path}/backups'));
    expect(await backupManager.backUpIfDue(), isNull);
    expect(await backupManager.backUpIfDue(every: Duration.zero), isNull);
    ledger.entryCommands.add(
      Entry(
        id: ledger.newId(),
        date: DateTime.utc(2026, 10, 2),
        type: EntryType.expense,
        amount: 80,
        account: cash.id,
        category: '飲食日常',
      ),
    );
    await ledger.settled;
    final weekly = await backupManager.backUpIfDue(every: Duration.zero);
    expect(weekly, isNotNull);
    // Changed since: both stay.
    expect(
      {
        for (final f in Directory('${first.directory.path}/backups').listSync())
          f.path,
      },
      {path, weekly},
    );

    final second = startupIn('second');
    expect(second.state, isA<NeedsSetup>());
    // A backup opens with its recovery code, not the app password.
    await second.restore(weekly!, code, recovery: true);
    final restored = await SqlLedgerDataSource(
      vaultOf(second).store,
      clock: clock,
    ).load();
    expect(restored.balanceService.balance(cash.id), 800);
    expect(restored.entries.inMonth(2026, 10), hasLength(2));
    expect(restored.account(cash.id).icon, 'safe');
    expect(restored.category('飲食日常').icon, 'food');
    vaultOf(second).close();
    first.lock();
  });

  test('the password and recovery code can be replaced', () async {
    final startup = startupIn('keys');
    final oldCode = await startup.setUp(password);
    final vault = vaultOf(startup);
    final backupManager = EncryptedBackupManager(startup, vault);
    await expectLater(
      backupManager.changePassword('not the password at all', changed),
      throwsA(
        isA<KeyRefused>().having((e) => e.message, 'message', '目前的密碼不正確'),
      ),
    );
    await backupManager.changePassword(password, changed);
    final newCode = await backupManager.newRecoveryCode();
    expect(newCode, isNot(oldCode));
    await backupManager.lock();
    expect(startup.state, isA<Locked>());

    await expectLater(
      startup.unlockWithPassword(password),
      throwsA(isA<KeyringException>()),
    );
    await startup.unlockWithPassword(changed);
    startup.lock();
    await expectLater(
      startup.unlockWithRecovery(oldCode),
      throwsA(isA<KeyringException>()),
    );
    await startup.unlockWithRecovery(newCode);
    // The code opened it; the password stays until a new one is set.
    expect(startup.passwordless, isFalse);
    expect(startup.needsNewPassword, isTrue);
    startup.lock();
    await startup.unlockWithPassword(changed);
    expect(startup.state, isA<Ready>());
    startup.lock();
  });

  test('locking keeps the changes still being written', () async {
    final startup = startupIn('pending');
    await startup.setUp(password);
    final vault = vaultOf(startup);
    final dataSource = SqlLedgerDataSource(vault.store, clock: clock);
    final ledger = await dataSource.load();
    final backupManager = EncryptedBackupManager(
      startup,
      vault,
      beforeLock: () => ledger.settled,
    );
    final cash = Account(ledger.newId(), '錢包', AccountKind.cash, 1000);
    ledger
      ..accountCommands.addAccount(cash)
      ..entryCommands.add(
        Entry(
          id: ledger.newId(),
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.expense,
          amount: 120,
          account: cash.id,
          category: '飲食日常',
        ),
      );
    await backupManager.lock();
    expect(startup.state, isA<Locked>());
    expect(ledger.problem.value, isNull);

    await startup.unlockWithPassword(password);
    final again = await SqlLedgerDataSource(
      vaultOf(startup).store,
      clock: clock,
    ).load();
    expect(again.balanceService.balance(cash.id), 880);
    startup.lock();
  });

  test('a ledger without a password can be given one', () async {
    final startup = startupIn('quiet');
    await startup.setUpWithoutPassword();
    final vault = vaultOf(startup);
    final backupManager = EncryptedBackupManager(startup, vault);
    expect(backupManager.hasPassword, isFalse);
    await backupManager.setPassword(changed);
    expect(backupManager.hasPassword, isTrue);
    expect(startup.passwordless, isFalse);
    await backupManager.lock();
    await startup.unlockWithPassword(changed);
    expect(startup.state, isA<Ready>());
    startup.lock();
  });

  test('the copy for Android\'s backup is written once per change, '
      'without the photos, and restores', () async {
    final startup = startupIn('cloud');
    final code = await startup.setUp(password);
    final vault = vaultOf(startup);
    final backupManager = EncryptedBackupManager(startup, vault);
    final dataSource = SqlLedgerDataSource(vault.store, clock: clock);
    final ledger = await dataSource.load();
    await ledger.settled;
    expect(backupManager.cloudCopyAt, isNull);
    expect(await backupManager.keepCloudCopy(), isTrue);
    expect(backupManager.cloudCopyAt, isNotNull);
    expect(
      await backupManager.keepCloudCopy(),
      isFalse,
      reason: 'nothing changed',
    );
    final receipts = Directory('${startup.directory.path}/receipts')
      ..createSync();
    File('${receipts.path}/photo.bin').writeAsBytesSync([1, 2, 3]);
    ledger.accountCommands.addAccount(
      Account(ledger.newId(), '錢包', AccountKind.cash, 0, icon: 'safe'),
    );
    await ledger.settled;
    expect(await backupManager.keepCloudCopy(), isTrue);
    expect(startup.folder.cloudCopy.parent.listSync(), hasLength(1));
    final copy = startup.folder.cloudCopy.path;
    await backupManager.lock();

    final phone = startupIn('new-phone');
    await phone.restore(copy, code, recovery: true);
    expect(phone.state, isA<Ready>());
    expect(
      Directory('${phone.directory.path}/receipts').existsSync(),
      isFalse,
      reason: 'no photos in the copy',
    );
    phone.lock();
  });

  group('two backups asked for at once', () {
    // Every backup is taken at the same millisecond, as two asked for in
    // one tick are.
    setUp(() => AppClock.use(clock));
    tearDown(AppClock.reset);

    test('the copy for Android\'s backup asked for twice at once is '
        'written once, and neither fails', () async {
      final startup = startupIn('cloud-twice');
      await startup.setUp(password);
      final backupManager = EncryptedBackupManager(startup, vaultOf(startup));
      final ledger = await SqlLedgerDataSource(
        vaultOf(startup).store,
        clock: clock,
      ).load();
      await ledger.settled;
      // Before the fix the second rename found its file gone:
      // PathNotFoundException (errno 2).
      final written = await Future.wait([
        backupManager.keepCloudCopy(),
        backupManager.keepCloudCopy(),
      ]);
      expect(written, [true, false]);
      expect(startup.folder.cloudCopy.existsSync(), isTrue);
      expect(startup.folder.cloudCopy.parent.listSync(), hasLength(1));
      expect(
        Directory('${startup.directory.path}/exports').listSync(),
        isEmpty,
        reason: 'nothing half written is left behind',
      );
      startup.lock();
    });

    test('backups written in the same millisecond each keep a file of '
        'their own', () async {
      final startup = startupIn('same-ms');
      await startup.setUp(password);
      final backupManager = EncryptedBackupManager(startup, vaultOf(startup));
      final paths = await Future.wait([
        backupManager.backUp(),
        backupManager.backUp(),
        backupManager.backUp(),
      ]);
      // 2026-10-03 04:00 UTC is 記帳本-<day>-<hhmmss><ms>; the second and
      // third of the same millisecond take -2 and -3.
      final names = [for (final p in paths) File(p).uri.pathSegments.last];
      expect(names.toSet(), hasLength(3));
      expect(names[1], endsWith('-2.etbk'));
      expect(names[2], endsWith('-3.etbk'));
      expect(
        Directory('${startup.directory.path}/backups')
            .listSync()
            .where((f) => f.path.endsWith('.part')),
        isEmpty,
      );
      startup.lock();
    });
  });

  group('the fingerprint switch', () {
    /// A ledger with a password on a phone that has a fingerprint key.
    Future<(Startup, EncryptedBackupManager)> onPhone(String name) async {
      final plain = startupIn(name);
      final startup = Startup(
        LedgerVault(
          plain.directory,
          codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
        ),
        device: DeviceUnlock('phone', _Key()),
      );
      await startup.setUp(password);
      return (startup, EncryptedBackupManager(startup, vaultOf(startup)));
    }

    test('it is there on a phone with a fingerprint, on once the password '
        'set it up; off, the fingerprint no longer opens the ledger; on '
        'again, it does', () async {
      final (startup, backupManager) = await onPhone('finger');
      expect(backupManager.canUseFingerprint, isTrue);
      expect(backupManager.fingerprintOn, isTrue);

      expect(await backupManager.turnFingerprint(on: false), isTrue);
      expect(backupManager.fingerprintOn, isFalse);
      startup.lock();
      await expectLater(
        startup.unlockWithDevice(),
        throwsA(const KeyringException(KeyringError.unknownDevice)),
      );
      await startup.unlockWithPassword(password);
      final again = EncryptedBackupManager(startup, vaultOf(startup));
      expect(again.fingerprintOn, isFalse, reason: 'not brought back');

      expect(await again.turnFingerprint(on: true), isTrue);
      expect(again.fingerprintOn, isTrue);
      startup.lock();
      expect(await startup.unlockWithDevice(), DeviceAnswer.opened);
      startup.lock();
    });

    test('a phone without one, or a ledger without a password, has no '
        'switch', () async {
      final none = startupIn('no-finger');
      await none.setUp(password);
      final without = EncryptedBackupManager(none, vaultOf(none));
      expect(without.canUseFingerprint, isFalse);
      expect(without.fingerprintOn, isFalse);
      none.lock();

      final plain = startupIn('no-password');
      final quiet = Startup(
        LedgerVault(
          plain.directory,
          codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
        ),
        device: DeviceUnlock('phone', _Key()),
      );
      await quiet.setUpWithoutPassword();
      expect(
        EncryptedBackupManager(quiet, vaultOf(quiet)).canUseFingerprint,
        isFalse,
      );
      quiet.lock();
    });
  });
}

/// Stands in for an Android Keystore key behind the fingerprint.
final class _Key implements DeviceKeyWrapper {
  final _secrets = <String, List<int>>{};

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) async {
    final handle = 'blob-${_secrets.length}';
    _secrets[handle] = List.of(secret);
    return handle.codeUnits;
  }

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async {
    final secret = _secrets[String.fromCharCodes(wrapped)];
    if (secret == null) throw StateError('not this device');
    return secret;
  }
}

/// A file made outside any [IOOverrides].
File _plain(String path) =>
    IOOverrides.runWithIOOverrides(() => File(path), _Plain());

final class _Plain extends IOOverrides {}

/// A backup being written whose last bytes never reach the disk: renamed
/// into place, it is cut short of its end.
final class _Cut implements File {
  _Cut(String path) : _file = _plain(path);

  final File _file;

  @override
  String get path => _file.path;

  @override
  Future<File> rename(String newPath) async {
    final bytes = _file.readAsBytesSync();
    _file.writeAsBytesSync(bytes.sublist(0, bytes.length - 20));
    return _file.rename(newPath);
  }

  @override
  bool existsSync() => _file.existsSync();

  @override
  void deleteSync({bool recursive = false}) => _file.deleteSync();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
