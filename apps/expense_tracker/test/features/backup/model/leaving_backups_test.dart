import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/features/backup/model/backup_names.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/encrypted_backup_manager.dart';
import 'package:expense_tracker/src/features/backup/model/leaving_backups.dart';
import 'package:expense_tracker/src/features/backup/model/outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';
import 'package:storage/storage.dart';

/// [copies], each read of the book it makes counted.
final class _Counted implements LeavingCopies {
  _Counted(this.copies, {this.failing = false});

  final LeavingCopies copies;

  /// Whether a write of several at once fails.
  final bool failing;
  var reads = 0;
  final written = <List<BackupPlace>>[];

  @override
  Directory get exports => copies.exports;

  @override
  Future<bool> cloudCopyDue() => copies.cloudCopyDue();

  @override
  Future<List<File>> writeInto(List<BackupPlace> places) async {
    reads++;
    written.add(places);
    if (failing) throw const FileSystemException('no room');
    return copies.writeInto(places);
  }

  @override
  Future<void> placeCloudCopy(File file) => copies.placeCloudCopy(file);

  @override
  Future<bool> keepCloudCopy() async {
    final kept = await copies.keepCloudCopy();
    if (kept) reads++;
    return kept;
  }
}

/// Review 144 R144-2 (WP4-L10): leaving the app with a change read the
/// whole book three times, once for each of the copy for Android's own
/// backup, the outbox's backup with the photos and its copy for Drive
/// without them; now once, for all three.
void main() {
  final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 3, 4)));
  late Directory directory;
  late Startup startup;
  late OpenVault vault;
  late EncryptedBackupManager backups;
  late BackupSettings preferences;

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('leaving-');
    startup = Startup(
      LedgerVault(
        directory,
        codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
      ),
      check: SqlLedgerDataSource.check,
    );
    await startup.setUp('correct horse battery');
    vault = switch (startup.state) {
      Ready(:final vault) => vault,
      _ => throw StateError('not open'),
    };
    backups = EncryptedBackupManager(startup, vault);
    final ledger = await SqlLedgerDataSource(vault.store, clock: clock).load();
    ledger.accountCommands.addAccount(
      Account(ledger.newId(), '錢包', AccountKind.cash, 0, icon: 'safe'),
    );
    await ledger.settled;
    Directory('${directory.path}/receipts').createSync();
    File('${directory.path}/receipts/r1.etr').writeAsBytesSync([1, 2, 3]);
    // The folder on the phone takes the photos; Drive its own copy
    // without them.
    preferences = BackupSettings()
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..update(driveLinked: true);
  });

  tearDown(() async {
    await backups.lock();
    directory.deleteSync(recursive: true);
  });

  Outbox outboxOf(LeavingCopies copies) => Outbox(
    directory,
    preferences,
    write: copies.writeInto,
    revision: () => backups.revision,
    ledger: backups.ledgerId,
    readable: [...BackupHeader.readable]..sort(),
    schedule: ({required on}) async {},
    facts: EncryptedBackupManager.facts,
  );

  /// The photos [file] carries, by name.
  Future<List<String>> photosIn(File file) async {
    final into = EncryptedDatabase.open(
      File('${directory.path}/check-${file.hashCode}.db'),
      StorageKey.random(),
    );
    try {
      final names = <String>[];
      await LedgerBackup.restore(
        file: file,
        keys: vault.keys,
        into: into,
        onFile: (name, _) async => names.add(name),
      );
      return names;
    } finally {
      into.close();
    }
  }

  test('a change left: the copy for Android, the outbox\'s backup and its '
      'copy for Drive, from one read of the book', () async {
    final counted = _Counted(backups);
    final outbox = outboxOf(counted);
    final failed = await keepOnLeaving(counted, cloud: true, outbox: outbox);
    expect(failed, isFalse);
    expect(counted.reads, 1);
    expect(counted.written.single, hasLength(3));
    final ready = Outbox.folderOf(directory);
    final files = [
      for (final f in ready.listSync())
        if (f.path.endsWith('.etbk')) f as File,
    ];
    expect(files, hasLength(2));
    final copy = startup.folder.cloudCopy;
    expect(copy.existsSync(), isTrue);
    expect(
      Directory('${directory.path}/exports').listSync(),
      isEmpty,
      reason: 'the copy is moved into place, nothing left beside',
    );
    // All three of the book at one revision, each whole and its own.
    final headers = [
      for (final f in [...files, copy])
        await LedgerBackup.verify(f, vault.keys),
    ];
    expect(headers.map((h) => h.revision).toSet(), {backups.revision});
    expect(headers.map((h) => h.backupId).toSet(), hasLength(3));
    final photos = [for (final f in files) (await photosIn(f)).length]..sort();
    expect(photos, [0, 1], reason: 'the folder\'s with, Drive\'s without');
    expect(await photosIn(copy), isEmpty);

    // Left again, nothing changed: nothing is read.
    expect(await keepOnLeaving(counted, cloud: true, outbox: outbox), isFalse);
    expect(counted.reads, 1);
  });

  test('with nothing for the outbox to write, the copy for Android is '
      'written on its own, once', () async {
    preferences = BackupSettings();
    final counted = _Counted(backups);
    expect(
      await keepOnLeaving(counted, cloud: true, outbox: outboxOf(counted)),
      isFalse,
    );
    expect(counted.reads, 1);
    expect(counted.written, isEmpty);
    expect(startup.folder.cloudCopy.existsSync(), isTrue);
    // Off Android, no copy for Android: only the outbox's.
    final off = _Counted(backups);
    expect(await keepOnLeaving(off, cloud: false), isFalse);
    expect(off.reads, 0);
  });

  test('the outbox\'s write failing still leaves the copy for Android, '
      'and is told', () async {
    final counted = _Counted(backups, failing: true);
    final recorded = ErrorLog.instance.count;
    final failed = await keepOnLeaving(
      counted,
      cloud: true,
      outbox: outboxOf(counted),
    );
    expect(failed, isTrue);
    expect(ErrorLog.instance.count, greaterThan(recorded));
    // Tried together, then on its own.
    expect(counted.reads, 2);
    expect(startup.folder.cloudCopy.existsSync(), isTrue);
  });
}
