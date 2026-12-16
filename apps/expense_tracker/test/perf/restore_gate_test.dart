import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/row_decoding.dart';
import 'package:expense_tracker/src/core/ledger/persistence/record_version.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

import '../support/held.dart';

/// The records [countedCheck] checked on this isolate: each isolate has
/// its own, so this one's stays 0 when they are checked on a worker.
var checkedHere = 0;

/// The app's check of a restored record ([SqlLedgerDataSource.check]),
/// counted.
void countedCheck(String shelf, String id, String body) {
  checkedHere++;
  SqlLedgerDataSource.check(shelf, id, body);
}

/// A restore does its whole pipeline (open, unzip, decode, check, write)
/// on a worker isolate, a chunk at a time, and checks each record with
/// one decode of its body (review 155 R155-1, DAT-03). Not a timing
/// gate: the checks and decodes on this, the screen's, isolate are
/// counted (`CheckDecodes`, while asserts run), the same on every
/// machine. Before: 200,100 `jsonDecode` here at 100,000 records, two a
/// record and one a chunk; the longest the isolate was held is printed,
/// as information (thresholds.md, "A restore on the computer").
void main() {
  /// The size gated: the book of review 155's probe.
  const total = 100000;

  String entryBody(int i) => jsonEncode({
    ...entryToJson(
      Entry(
        id: 'e$i',
        date: DateTime.utc(2020 + i % 6, 1 + i % 12, 1 + i % 28),
        type: EntryType.expense,
        amount: 100 + i % 5000,
        account: 'acct-${i % 7}',
        category: '飲食日常',
        note: '午餐 ${i % 97}',
        merchant: '店家${i % 300}',
        tags: i % 7 == 0 ? const ['家用'] : const [],
      ),
    ),
    '_v': recordVersion,
  });

  /// A record of each kind the check weighs apart, beside the entries.
  const others = [
    ('market', 'quotes', '{"prices":{"2330":600.0},"on":"2026-10-03"}'),
    ('receipt', 'e1', 'e1.etr'),
    ('gone', 'e9', '{"at":1761000000000}'),
    ('later-kind', 'x', '{"what":"a later version\'s"}'),
  ];

  late Directory dir;
  late UnlockedKeyring keys;
  late File backup;

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('restore-gate-');
    keys = (await KeyringCodec(
      kdf: PasswordKdf.insecureForTests,
    ).create('correct horse battery')).unlocked;
    final source = EncryptedDatabase.open(
      File('${dir.path}/source.db'),
      StorageKey.random(),
    );
    try {
      source.write((w) {
        for (final (shelf, id, body) in others) {
          w.put(shelf, id, body);
        }
        for (var i = 0; i < total; i++) {
          w.put('entry', 'e$i', entryBody(i));
        }
      });
      backup = File('${dir.path}/b.etbk');
      await LedgerBackup.write(
        store: source,
        keys: keys,
        file: backup,
        backupId: 'restore-gate',
        createdAt: DateTime.utc(2026, 12, 16),
      );
    } finally {
      source.close();
    }
  });

  tearDownAll(() => dir.deleteSync(recursive: true));

  var stores = 0;
  EncryptedDatabase target() {
    final store = EncryptedDatabase.open(
      File('${dir.path}/into-${stores++}.db'),
      StorageKey.random(),
    );
    addTearDown(store.close);
    return store;
  }

  test('a restore of $total records checks and decodes none of them on '
      'the screen\'s isolate', () async {
    final into = target();
    checkedHere = 0;
    CheckDecodes.reset();
    final took = Stopwatch()..start();
    final held = await timeHeld(
      () => LedgerBackup.restore(
        file: backup,
        keys: keys,
        into: into,
        accept: countedCheck,
      ),
    );
    // ignore: avoid_print
    print(
      'RESTORE $total records: checked here $checkedHere, decoded here '
      '${CheckDecodes.count}, held ${held.heldUs ~/ 1000} ms of '
      '${took.elapsedMilliseconds} ms (${held.load})',
    );
    expect(into.count, total + others.length);
    expect(checkedHere, 0);
    expect(CheckDecodes.count, 0);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('the check decodes each record once', () {
    CheckDecodes.reset();
    const sample = 1000;
    for (final (shelf, id, body) in others) {
      SqlLedgerDataSource.check(shelf, id, body);
    }
    for (var i = 0; i < sample; i++) {
      SqlLedgerDataSource.check('entry', 'e$i', entryBody(i));
    }
    // The later kind's shelf is not read, so not decoded.
    expect(CheckDecodes.count, sample + others.length - 1);
  });

  test('a record the check refuses still fails the restore, the old '
      'figures out of its error', () async {
    checkedHere = 0;
    final source = target();
    source.write((w) {
      for (var i = 0; i < 1500; i++) {
        w.put('entry', 'e$i', entryBody(i));
      }
      w.put('entry', 'secret-id', '{"amount":"not a number 4321"}');
    });
    final file = File('${dir.path}/bad.etbk');
    await LedgerBackup.write(
      store: source,
      keys: keys,
      file: file,
      backupId: 'bad',
      createdAt: DateTime.utc(2026, 12, 16),
    );
    await expectLater(
      LedgerBackup.restore(
        file: file,
        keys: keys,
        into: target(),
        accept: countedCheck,
      ),
      throwsA(
        isA<BackupException>()
            .having((e) => e.problem, 'problem', BackupProblem.invalidContent)
            .having((e) => '$e', 'text', isNot(contains('secret-id')))
            .having((e) => '$e', 'text', isNot(contains('4321'))),
      ),
    );
    expect(checkedHere, 0);
  });
}
