import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:vault/ledger_backup.dart' show LedgerBackup;
import 'package:expense_tracker/src/features/backup/model/encrypted_backup_manager.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_folder.dart';

void main() {
  late Directory directory;
  late FakeFolder folder;
  late BackupSettings preferences;
  late DateTime now;
  var revision = 1;
  var ledger = 'ledger-one';
  var ledgerLineage = 'one';

  setUp(() {
    directory = Directory.systemTemp.createTempSync('phone-backup-');
    folder = FakeFolder();
    preferences = BackupSettings();
    now = DateTime(2026, 10, 27, 9);
    revision = 1;
    ledger = 'ledger-one';
    ledgerLineage = 'one';
  });
  tearDown(() => directory.deleteSync(recursive: true));

  /// What the fake backups say of themselves: `backup 3 B` holds revision
  /// 3 of lineage B, `backup 3` revision 3, written before backups said
  /// their lineage.
  final BackupFacts facts = (
    start: 64,
    extent: (first) => first.length,
    markIn: (leading) {
      final said = RegExp(r'^backup (\d+)(?: (\w+))?$')
          .firstMatch(utf8.decode(leading));
      if (said == null) throw const FormatException('not a backup');
      return (revision: int.parse(said[1]!), lineage: said[2]);
    },
  );

  PhoneBackup backup({bool reads = false}) => PhoneBackup(
    folder,
    preferences,
    withBackup: (use) async {
      final file = File('${directory.path}/backup.etbk')
        ..writeAsStringSync('backup $revision $ledgerLineage');
      await use(file);
    },
    revision: () => revision,
    ledger: ledger,
    facts: reads ? facts : null,
    clock: () => now,
  );

  test('choosing a folder writes the first backup into it', () async {
    final phone = backup();
    expect(await phone.choose(), isTrue);
    expect(phone.on, isTrue);
    expect(phone.folderName, '備份');
    expect(folder.files.keys, [phone.nameAt(now)]);
    expect(phone.backedUp, now);
  });

  test('a cancelled chooser changes nothing', () async {
    folder.picks = false;
    final phone = backup();
    expect(await phone.choose(), isFalse);
    expect(phone.on, isFalse);
    expect(folder.files, isEmpty);
  });

  test(
    'a folder Android will not keep is said so and nothing is set',
    () async {
      folder.rejects = true;
      final phone = backup();
      await expectLater(phone.choose(), throwsA(isA<FolderRejected>()));
      expect(phone.on, isFalse);
      expect(folder.files, isEmpty);
    },
  );

  test('a backup comes weekly, or daily, and only after a change', () async {
    final phone = backup();
    await phone.choose();
    now = now.add(const Duration(days: 2));
    revision = 2;
    expect(await phone.backUpIfDue(), isFalse, reason: 'not a week yet');
    phone.setDaily(true);
    expect(await phone.backUpIfDue(), isTrue);
    now = now.add(const Duration(days: 2));
    expect(await phone.backUpIfDue(), isFalse, reason: 'nothing changed');
  });

  test('the newest of the last 7 days, 4 weeks and 6 months of its '
      'own are kept; other files are left', () async {
    folder.files['相片.jpg'] = 'mine';
    // Another ledger's backup, such as the one before a restore.
    folder.files['記帳本-other-20260101-0900.etbk'] = 'other';
    final phone = backup(reads: true);
    await phone.choose();
    phone.setDaily(true);
    final first = phone.nameAt(now);
    for (var day = 1; day <= 120; day++) {
      now = now.add(const Duration(days: 1));
      revision++;
      expect(await phone.backUpIfDue(), isTrue);
    }
    final ours =
        folder.files.keys.where((n) => n.startsWith('記帳本-ledger-')).toList()
          ..sort();
    expect(ours.length, inInclusiveRange(7, 7 + 4 + 6));
    expect(ours.last, phone.nameAt(now));
    // A week of days, and one from about four months back.
    expect(ours.reversed.take(7), [
      for (var d = 0; d < 7; d++) phone.nameAt(now.subtract(Duration(days: d))),
    ]);
    expect(
      ours.first.compareTo(
        phone.nameAt(now.subtract(const Duration(days: 90))),
      ),
      lessThan(0),
    );
    expect(ours, isNot(contains(first)));
    expect(folder.files['相片.jpg'], 'mine');
    expect(folder.files['記帳本-other-20260101-0900.etbk'], 'other');
  });

  test('a backup taken while the clock was a year on does not stop '
      'the next ones once the clock is put right, and is not taken for '
      'the newest', () async {
    final phone = backup(reads: true);
    phone.setDaily(true);
    await phone.choose();
    final right = now;
    now = DateTime(2027, 10, 27, 9);
    revision = 2;
    expect(await phone.backUpIfDue(), isTrue);
    final ahead = phone.nameAt(now);
    now = right.add(const Duration(days: 1));
    var written = 0;
    for (var day = 0; day < 60; day++) {
      now = now.add(const Duration(days: 1));
      revision++;
      if (await phone.backUpIfDue()) written++;
    }
    expect(written, 60);
    expect(phone.backedUp, now);
    // The last week of days kept, newest first by revision: the one named
    // 2027 is the oldest, kept only as its own month's.
    expect(
      folder.files.keys,
      containsAll([
        for (var d = 0; d < 7; d++)
          phone.nameAt(now.subtract(Duration(days: d))),
      ]),
    );
    final named = folder.files.keys.toList()..sort();
    expect(named.last, ahead);
  });

  test('one written while the clock was reset to 2016 is not let '
      'go as it is written for its name', () async {
    final phone = backup(reads: true);
    phone.setDaily(true);
    await phone.choose();
    for (var day = 1; day <= 20; day++) {
      now = now.add(const Duration(days: 1));
      revision++;
      await phone.backUpIfDue();
    }
    now = DateTime(2016, 10, 8, 9);
    revision++;
    await phone.backUpNow();
    expect(folder.files.keys, contains(phone.nameAt(now)));
    expect(phone.backedUp, now);
  });

  test('a backup that does not read back as the one written lets '
      'none go, is not noted, and is said', () async {
    final phone = backup(reads: true);
    phone.setDaily(true);
    await phone.choose();
    for (var day = 1; day <= 12; day++) {
      now = now.add(const Duration(days: 1));
      revision++;
      await phone.backUpIfDue();
    }
    final before = {...folder.files.keys};
    final noted = phone.backedUp;
    folder.garbles = true;
    now = now.add(const Duration(days: 1));
    revision++;
    expect(await phone.backUpIfDue(), isFalse);
    expect(phone.problem, isNotNull);
    expect(phone.backedUp, noted);
    // The copy that did not read back is taken away, so a
    // backup tried again and again leaves none behind.
    expect(folder.files.keys.toSet(), before);
    now = now.add(const Duration(hours: 1));
    expect(await phone.backUpIfDue(), isFalse);
    expect(folder.files.keys.toSet(), before);
  });

  test('half a backup left by a write cut short is none of those kept: '
      'the whole ones of its days stay', () async {
    final phone = backup(reads: true);
    phone.setDaily(true);
    await phone.choose();
    final whole = phone.nameAt(now);
    // The same evening a later one, of which only the start came.
    now = now.add(const Duration(hours: 9));
    final half = phone.nameAt(now);
    folder
      ..files[half] = 'backup 2 one'
      ..halves.add(half);
    now = now.add(const Duration(hours: 15));
    revision = 3;
    expect(await phone.backUpIfDue(), isTrue);
    expect(folder.files.keys, containsAll([whole, half, phone.nameAt(now)]));
  });

  test('a folder that keeps only part of what it was given is said, and '
      'lets none go', () async {
    final phone = backup(reads: true);
    await phone.choose();
    final noted = phone.backedUp;
    final before = {...folder.files.keys};
    folder.halved = true;
    now = now.add(const Duration(days: 8));
    revision++;
    expect(await phone.backUpIfDue(), isFalse);
    expect(phone.problem, contains('FolderCopyUnread'));
    expect(phone.backedUp, noted);
    expect(folder.files.keys.toSet(), before);
  });

  group('once the new backup is there', () {
    /// A folder with 40 daily backups, and the next one due.
    Future<PhoneBackup> forty() async {
      final phone = backup(reads: true);
      phone.setDaily(true);
      await phone.choose();
      for (var day = 1; day < 40; day++) {
        now = now.add(const Duration(days: 1));
        revision++;
        folder.files[phone.nameAt(now)] = 'backup $revision one';
      }
      expect(folder.files, hasLength(40));
      now = now.add(const Duration(days: 1));
      revision++;
      return phone;
    }

    void stands(PhoneBackup phone) {
      expect(phone.problem, isNull);
      expect(phone.backedUp, now);
      expect(preferences.phoneRevision, revision);
      expect(folder.files.keys, contains(phone.nameAt(now)));
    }

    test('a folder that does not list its files lets none go, and the '
        'backup stands', () async {
      final phone = await forty();
      folder.unlisted = true;
      expect(await phone.backUpIfDue(), isTrue);
      stands(phone);
      expect(folder.files, hasLength(41));
    });

    test('nor does one that says its list is not all of it', () async {
      final phone = await forty();
      folder.leftOut.add('記帳本-ledger-20261027-0900.etbk');
      expect(await phone.backUpIfDue(), isTrue);
      stands(phone);
      expect(folder.files, hasLength(41));
    });

    test('an older one that cannot be taken away holds back neither the '
        'others nor the backup', () async {
      final phone = await forty();
      const stuck = '記帳本-ledger-20261101-0900.etbk';
      folder.stuck.add(stuck);
      expect(await phone.backUpIfDue(), isTrue);
      stands(phone);
      expect(folder.files.keys, contains(stuck));
      expect(folder.files.length, lessThan(20));
    });
  });

  test('a change kept while the backup is written is noted as '
      'the revision the backup holds, not said to be unread', () async {
    final phone = PhoneBackup(
      folder,
      preferences,
      withBackup: (use) async {
        // An edit kept between asking the revision and writing.
        revision++;
        final file = File('${directory.path}/backup.etbk')
          ..writeAsStringSync('backup $revision $ledgerLineage');
        await use(file);
      },
      revision: () => revision,
      ledger: ledger,
      facts: facts,
      clock: () => now,
    );
    await phone.choose();
    expect(phone.problem, isNull);
    expect(phone.backedUp, now);
    expect(preferences.phoneRevision, 2);
  });

  test('a folder that gives no id, the copy found by its '
      'name not reading back: the older backup of that name is not taken '
      'away', () async {
    final phone = backup(reads: true);
    await phone.choose();
    final name = phone.nameAt(now);
    expect(folder.files[name], 'backup 1 one');
    // The second backup in the minute, named apart by the folder, which
    // does not say so.
    folder
      ..keepsBoth = true
      ..tellsId = false;
    revision = 2;
    await expectLater(phone.backUpNow(), throwsA(isA<FolderCopyUnread>()));
    expect(folder.files[name], 'backup 1 one', reason: 'the older backup kept');
  });

  test('a book restored keeps the backups of its history before '
      'the restore beside its own', () async {
    final phone = backup(reads: true);
    await phone.choose();
    phone.setDaily(true);
    // A history of a year, daily.
    for (var day = 1; day <= 365; day++) {
      now = now.add(const Duration(days: 1));
      revision++;
      await phone.backUpIfDue();
    }
    final before = {...folder.files.keys};
    // Restored from an old backup: a new history, its revisions lower.
    ledgerLineage = 'restored';
    revision = 40;
    for (var day = 1; day <= 30; day++) {
      now = now.add(const Duration(days: 1));
      revision++;
      await phone.backUpIfDue();
    }
    final kept = {...folder.files.keys};
    // The history before keeps its newest, and its weeks and months.
    expect(kept.intersection(before), hasLength(greaterThanOrEqualTo(7)));
    expect(kept, contains(before.reduce((a, b) => a.compareTo(b) > 0 ? a : b)));
  });

  test('two backups in one minute, the folder naming the second '
      'apart, each read back as itself', () async {
    folder.keepsBoth = true;
    final phone = backup(reads: true);
    await phone.choose();
    revision = 2;
    await phone.backUpNow();
    expect(phone.problem, isNull);
    expect(phone.backedUp, now);
    expect(preferences.phoneRevision, 2);
    // The one of revision 1 is let go, its day having a newer one.
    expect(folder.files.values, ['backup 2 one']);
  });

  test('a folder no longer allowed is a problem, not a crash', () async {
    final phone = backup();
    await phone.choose();
    folder.allowedNow = false;
    now = now.add(const Duration(days: 8));
    revision = 2;
    expect(await phone.backUpIfDue(), isFalse);
    expect(phone.problem, isNotNull);
    expect(phone.busy, isFalse);
  });

  test('a folder that refuses is noted as denied, by a backup or a '
      'check, until a folder is chosen', () async {
    final phone = backup();
    await phone.choose();
    expect(phone.denied, isFalse);
    folder.allowedNow = false;
    // The background job's refusal: found by asking the folder.
    await phone.check();
    expect(phone.denied, isTrue);
    folder.allowedNow = true;
    await phone.check();
    expect(phone.denied, isFalse);
    folder.allowedNow = false;
    now = now.add(const Duration(days: 8));
    revision = 2;
    expect(await phone.backUpIfDue(), isFalse);
    expect(phone.denied, isTrue);
    // Chosen again, the chooser grants the folder anew.
    folder.allowedNow = true;
    await phone.choose();
    expect(phone.denied, isFalse);
    // Stopped, nothing is said of a folder.
    folder.allowedNow = false;
    await phone.check();
    await phone.stop();
    expect(phone.denied, isFalse);
    await phone.check();
    expect(phone.denied, isFalse);
  });

  test('stopping gives the folder back and keeps its backups', () async {
    final phone = backup();
    await phone.choose();
    await phone.stop();
    expect(phone.on, isFalse);
    expect(folder.allowedNow, isFalse);
    expect(folder.files, hasLength(1));
  });

  test('the backups written before a reset of the keys are found by the '
      'time in their names, in its minute by when they were written, and '
      'deleted only when asked', () async {
    folder.files['相片.jpg'] = 'mine';
    folder.files['記帳本-other-20260101-0900.etbk'] = 'other';
    final phone = backup();
    await phone.choose(); // 2026-10-27 09:00
    now = DateTime(2026, 10, 28, 10, 30);
    revision = 2;
    await phone.backUpNow();
    final first = phone.nameAt(DateTime(2026, 10, 27, 9));
    final second = phone.nameAt(now);
    expect(first, '記帳本-ledger-20261027-0900.etbk');
    expect(second, '記帳本-ledger-20261028-1030.etbk');
    // Reset at 10:30:40, in the minute of the second backup.
    final reset = DateTime(2026, 10, 28, 10, 30, 40);
    folder.modifiedAt[second] = DateTime(2026, 10, 28, 10, 30, 50);
    expect(
      [
        for (final f in await phone.writtenBefore(
          reset,
          epoch: 2,
          head: EncryptedBackupManager.head,
        ))
          f.name,
      ],
      [first],
    );
    folder.modifiedAt[second] = DateTime(2026, 10, 28, 10, 30, 20);
    final old = await phone.writtenBefore(
      reset,
      epoch: 2,
      head: EncryptedBackupManager.head,
    );
    expect([for (final f in old) f.name], [second, first]);
    // Nothing went until asked.
    expect(folder.files, hasLength(4));
    for (final file in old) {
      await phone.remove(file.id);
    }
    expect(folder.files.keys.toSet(), {
      '相片.jpg',
      '記帳本-other-20260101-0900.etbk',
    });
    // With no folder chosen there is nothing to list.
    await phone.stop();
    expect(
      await phone.writtenBefore(
        reset,
        epoch: 2,
        head: EncryptedBackupManager.head,
      ),
      isEmpty,
    );
  });

  test('a backup in the folder is read only as far as its header: '
      'its first 12 bytes, then exactly the header', () async {
    // A real backup's start, padded past the 1 MiB once read whole, as a
    // large book with photos makes.
    final real = File('test/fixtures/books/0.22.0/backup.etbk')
        .readAsBytesSync();
    final large = [...real, ...List.filled(2 * 1024 * 1024, 0)];
    final header =
        8 +
        4 +
        ByteData.sublistView(Uint8List.fromList(real.sublist(8, 12)))
            .getUint32(0);
    final phone = PhoneBackup(
      folder,
      preferences,
      withBackup: (use) async {
        final file = File('${directory.path}/backup.etbk')
          ..writeAsBytesSync(large);
        await use(file);
      },
      revision: () => revision,
      ledger: ledger,
      facts: EncryptedBackupManager.facts,
      clock: () => now,
    );
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    for (var day = 1; day <= 16; day++) {
      folder.bytes[phone.nameAt(DateTime(2026, 10, day, 9))] = large;
      folder.files[phone.nameAt(DateTime(2026, 10, day, 9))] = '';
    }
    await phone.backUpNow();
    expect(phone.problem, isNull);
    expect(folder.heads, 17 * 2);
    // 17 × 890 bytes, where each read 1 MiB and 12 before (17.8 MB).
    expect(folder.headBytes, 17 * (12 + header));
    folder.headBytes = 0;
    final left = folder.files.length;
    final old = await phone.writtenBefore(
      now,
      epoch: 99,
      head: EncryptedBackupManager.head,
    );
    expect(old, hasLength(left));
    expect(folder.headBytes, left * (12 + header));
  });

  test('a backup file on the phone is read as far as its header '
      'too: markOfFile and sealedWith ask 12 bytes, then the header', () async {
    final real = File('test/fixtures/books/0.22.0/backup.etbk')
        .readAsBytesSync();
    final asked = <int>[];
    final leading = await headerBytes(
      LedgerBackup.headerStart,
      LedgerBackup.headerExtent,
      (bytes) async {
        asked.add(bytes);
        return real.sublist(0, bytes);
      },
    );
    expect(asked, [12, LedgerBackup.headerExtent(real)]);
    expect(asked.last, lessThan(4096));
    expect(EncryptedBackupManager.facts.markIn(leading).revision, isPositive);
    final file = File('${directory.path}/large.etbk')
      ..writeAsBytesSync([...real, ...List.filled(2 * 1024 * 1024, 0)]);
    expect(
      await markOfFile(EncryptedBackupManager.facts, file, step: 't'),
      EncryptedBackupManager.facts.markIn(real),
    );
    expect(
      await sealedWith(EncryptedBackupManager.head, 1, file, step: 't'),
      isTrue,
    );
  });

  test(
    'a backup is sealed with the keys of now only at their own epoch: '
    'not before it, and not after it, which another keyring sealed',
    () async {
      // The epoch in a backup's first byte, as the header names it.
      final head = (
        start: 1,
        extent: (List<int> _) => 1,
        epochIn: (List<int> leading) => leading.first,
      );
      Future<bool> sealed(int written, int now) async {
        final file = File('${directory.path}/epoch-$written.etbk')
          ..writeAsBytesSync([written, 0, 0]);
        return sealedWith(head, now, file, step: 'test');
      }

      expect(await sealed(2, 3), isFalse, reason: 'earlier: the old keys');
      expect(await sealed(3, 3), isTrue, reason: 'equal: the keys of now');
      // A book restored from an older backup holds fewer backup keys than
      // the one it replaced: a backup of that one, still in the outbox,
      // names a later epoch and is not this book's to send.
      expect(await sealed(4, 3), isFalse, reason: 'later: another keyring');
      final unread = File('${directory.path}/empty.etbk')..writeAsBytesSync([]);
      expect(await sealedWith(head, 3, unread, step: 'test'), isFalse);
      // Which backups are old is the other side, and keeps its own rule.
      expect(sealedBefore(2, 3), isTrue);
      expect(sealedBefore(3, 3), isFalse);
      expect(sealedBefore(4, 3), isFalse);
    },
  );
}
