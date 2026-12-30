import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/features/backup/model/encrypted_backup_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

/// When the weekly backup is taken, which are kept, and what is kept
/// before a restore, on the days the app's clock is set to.
void main() {
  late Directory directory;
  late Startup startup;
  late Ledger ledger;
  late EncryptedBackupManager backups;
  late FixedClock clock;
  late OpenVault vault;

  setUp(() async {
    clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 3, 4)));
    AppClock.use(clock);
    directory = Directory.systemTemp.createTempSync('backup-schedule-');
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
      _ => throw StateError('Not open'),
    };
    ledger = await SqlLedgerDataSource(vault.store, clock: clock).load();
    backups = EncryptedBackupManager(startup, vault);
    // Backups carry no app password: one that opens them is set apart.
    await backups.setBackupPassphrase('correct horse battery');
  });

  tearDown(() {
    AppClock.reset();
    if (startup.state is Ready) startup.lock();
    directory.deleteSync(recursive: true);
  });

  /// Some change to the book, so a backup has something new to keep.
  Future<void> change() async {
    ledger.accountCommands.addAccount(
      Account(ledger.newId(), '錢包', AccountKind.cash, 0),
    );
    await ledger.settled;
  }

  List<String> kept() => [
    for (final f in Directory('${startup.directory.path}/backups').listSync())
      f.uri.pathSegments.last,
  ]..sort();

  test('the weekly backup waits a week and for a change', () async {
    expect(await backups.backUpIfDue(), isNotNull, reason: 'none yet');
    await change();
    clock.advance(const Duration(days: 6));
    expect(await backups.backUpIfDue(), isNull, reason: 'six days on');
    clock.advance(const Duration(days: 2));
    expect(await backups.backUpIfDue(), isNotNull, reason: 'eight, changed');
    clock.advance(const Duration(days: 8));
    expect(await backups.backUpIfDue(), isNull, reason: 'nothing changed');
    expect(kept(), hasLength(2));
  });

  test('kept by day, week and month: the newest 7, and the newest of each '
      'of the 6 newest months', () async {
    for (var week = 0; week < 30; week++) {
      await change();
      clock.advance(const Duration(days: 8));
      await backups.backUpIfDue();
    }
    // Named by the day they were taken (yyyymmdd); 8 days apart, each in
    // a week of its own.
    String ymd(DateTime at) =>
        '${at.year}${'${at.month}'.padLeft(2, '0')}'
        '${'${at.day}'.padLeft(2, '0')}';
    final taken = [
      for (var round = 0; round < 30; round++)
        ymd(clock.now().value.subtract(Duration(days: 8 * round))),
    ];
    final months = <String>{};
    final expected = {
      ...taken.take(7),
      for (final day in taken)
        if (months.length < 6 && months.add(day.substring(0, 6))) day,
    };
    expect({for (final name in kept()) name.split('-')[1]}, expected);
    expect(months, hasLength(6));
  });

  test('each restore starts a lineage; the app keeps three of them, the '
      'book\'s own whole, older ones go', () async {
    final lineages = <String>[];
    for (var restore = 0; restore < 5; restore++) {
      // As a restore does: the book goes on in a new lineage.
      vault.store.write(
        (w) => w.setMeta(BookLineage.key, BookLineage.fresh()),
        counts: false,
      );
      lineages.add(BookLineage.of(vault.store)!);
      for (var week = 0; week < 2; week++) {
        await change();
        clock.advance(const Duration(days: 8));
        expect(await backups.backUpIfDue(), isNotNull);
      }
    }
    final held = <String?>{};
    for (final name in kept()) {
      final header = await LedgerBackup.readHeader(
        File('${startup.directory.path}/backups/$name'),
      );
      held.add(header.lineage);
    }
    expect(held, lineages.skip(2).toSet());
    expect(kept(), hasLength(2 * 3));
  });

  test(
    'a newest backup that cannot be read is replaced by a good one',
    () async {
      final first = await backups.backUpIfDue();
      File(first!).writeAsStringSync('cut short');
      // Not due by its age, unknown by its header: written again.
      expect(await backups.backUpIfDue(), isNotNull);
    },
  );

  test('a backup cut short while written is never one of those kept', () async {
    for (var week = 0; week < 5; week++) {
      await change();
      clock.advance(const Duration(days: 8));
      await backups.backUpIfDue();
    }
    // As the phone stopping the app part way leaves it: newest by name.
    File('${startup.directory.path}/backups/記帳本-20991231-000000000.etbk.part')
        .writeAsStringSync('cut short');
    await change();
    clock.advance(const Duration(days: 8));
    expect(await backups.backUpIfDue(), isNotNull);
    final whole = [
      for (final name in kept())
        if (name.endsWith('.etbk')) name,
    ];
    // Six taken, all within the 7 days kept.
    expect(whole, hasLength(6));
    for (final name in whole) {
      // Every one kept opens.
      await LedgerBackup.readHeader(
        File('${startup.directory.path}/backups/$name'),
      );
    }
  });

  test('a finished backup leaves nothing half written beside it', () async {
    await backups.backUp();
    expect(kept().where((name) => name.endsWith('.part')), isEmpty);
  });

  test('a backup that fails part way leaves no backup behind', () async {
    await backups.backUp();
    final before = kept();
    // A receipt that cannot be read, met after the backup has begun: a
    // socket where a photo would be.
    final receipts = Directory('${directory.path}/receipts')..createSync();
    final socket = await ServerSocket.bind(
      InternetAddress(
        '${receipts.path}/photo.jpg',
        type: InternetAddressType.unix,
      ),
      0,
    );
    addTearDown(socket.close);
    clock.advance(const Duration(seconds: 1));
    await expectLater(
      backups.backUp(withPhotos: true),
      throwsA(isA<FileSystemException>()),
    );
    expect(kept(), before);
    // Unix sockets: not on Windows.
  }, skip: Platform.isWindows);

  test('two taken in the same instant keep apart', () async {
    final a = await backups.backUp();
    final b = await backups.backUp();
    expect(a, isNot(b));
    expect(b, endsWith('-2.etbk'));
  });

  test('before a restore the two kept last stay, and what Android brought '
      'back is never let go', () async {
    final folder = startup.folder.beforeRestore..createSync(recursive: true);
    final brought = File('${folder.path}/brought-back-1.etbk')
      ..writeAsStringSync('from Android');
    brought.setLastModifiedSync(DateTime(2020));
    final kept = <String>[];
    for (var i = 0; i < 3; i++) {
      clock.advance(const Duration(minutes: 1));
      final path = await backups.restoreAnother();
      // Each kept one written a little later than the one before.
      File(path).setLastModifiedSync(DateTime(2026, 1, 1, 0, i));
      kept.add(path);
      await startup.unlockWithPassword('correct horse battery');
      backups = EncryptedBackupManager(startup, switch (startup.state) {
        Ready(:final vault) => vault,
        _ => throw StateError('Not open'),
      });
    }
    final left = [for (final f in folder.listSync()) f.path]..sort();
    expect(left, [brought.path, kept[1], kept[2]]..sort());
    // The lock screen opens on restoring once, then no more.
    expect(startup.takeRestore(), isTrue);
    expect(startup.takeRestore(), isFalse);
  });

  group('a restore that fails leaves the book as it was', () {
    Future<void> failsAndKeeps(String path, String secret, Matcher why) async {
      await change();
      final accounts = ledger.accounts.all.length;
      await backups.restoreAnother();
      await expectLater(startup.restore(path, secret), throwsA(why));
      // The book in place opens as before, with all it held.
      await startup.unlockWithPassword('correct horse battery');
      final vault = switch (startup.state) {
        Ready(:final vault) => vault,
        _ => throw StateError('Not open'),
      };
      final after = await SqlLedgerDataSource(vault.store, clock: clock).load();
      expect(after.accounts.all, hasLength(accounts));
    }

    test('a backup cut short', () async {
      final path = await backups.backUp();
      final bytes = File(path).readAsBytesSync();
      File(path).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
      await failsAndKeeps(
        path,
        'correct horse battery',
        isA<BackupException>().having(
          (e) => e.problem,
          'problem',
          BackupProblem.invalidFormat,
        ),
      );
    });

    test('a wrong password', () async {
      final path = await backups.backUp();
      await failsAndKeeps(
        path,
        'not the password at all',
        equals(const KeyringException(KeyringError.wrongSecret)),
      );
    });

    test('a backup from a newer app', () async {
      final path = await backups.backUp();
      final bytes = File(path).readAsBytesSync();
      // The header names its version after the magic and frame length.
      final text = String.fromCharCodes(bytes);
      final named = '"version":${BackupHeader.current}'.allMatches(text);
      // The header, and its spare copy.
      expect(named, hasLength(2));
      for (final version in named) {
        bytes[version.end - 1] = '9'.codeUnitAt(0);
      }
      File(path).writeAsBytesSync(bytes);
      await failsAndKeeps(
        path,
        'correct horse battery',
        isA<BackupException>().having(
          (e) => e.problem,
          'problem',
          BackupProblem.unsupportedVersion,
        ),
      );
    });
  });
}
