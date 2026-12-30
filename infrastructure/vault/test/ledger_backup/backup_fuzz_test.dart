import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:storage/storage.dart';
import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

/// A real backup and keyring damaged at random (seeded). A backup
/// restores whole or is refused with a BackupException, never anything
/// else, and a damaged one never restores as if whole; told to save what
/// is left, it never gives a record that was not in it, nor a number of
/// those lost that does not add up. A keyring is read or refused with a
/// KeyringException. A few dozen cases here;
/// `FUZZ_CASES=2000` for a nightly run.
void main() {
  final cases = int.tryParse(Platform.environment['FUZZ_CASES'] ?? '') ?? 60;
  // The default time limit is for the default count: a nightly run's
  // limit grows with its cases (60 take a few seconds; 600 were measured
  // at about a minute).
  final scaled = Timeout.factor(max(1, cases / 60) * 2);
  final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);
  late Directory directory;
  late UnlockedKeyring keys;
  late Uint8List whole;
  var made = 0;

  EncryptedDatabase store() => EncryptedDatabase.open(
    File('${directory.path}/s${made++}.db'),
    StorageKey.random(),
  );

  setUpAll(() async {
    directory = Directory.systemTemp.createTempSync('backup-fuzz-');
    keys = (await codec.create('correct horse battery')).unlocked;
    final source = store()
      ..write((w) {
        for (var i = 1; i <= 30; i++) {
          w.put('entry', 'e$i', '{"note":"${'x' * 200}","i":$i}');
        }
      });
    final box = await FileBox.derive(keys, FileBox.receipts);
    final file = File('${directory.path}/whole.etbk');
    await LedgerBackup.write(
      store: source,
      keys: keys,
      file: file,
      backupId: 'b',
      createdAt: DateTime.utc(2026, 11, 22),
      chunkSize: 7,
      files: {
        for (final name in ['a.etr', 'b.etr'])
          name: File('${directory.path}/$name')
            ..writeAsBytesSync(
              await box.seal(name, List.generate(2500, (i) => i % 251)),
            ),
      },
    );
    source.close();
    whole = file.readAsBytesSync();
  });

  tearDownAll(() => directory.deleteSync(recursive: true));

  /// How restoring [bytes] ended: the records and files restored with
  /// those told as lost, or the problem.
  Future<String> restore(Uint8List bytes, {bool salvage = false}) async {
    final file = File('${directory.path}/case.etbk')..writeAsBytesSync(bytes);
    final into = store();
    var files = 0;
    try {
      final loss = await LedgerBackup.restore(
        file: file,
        keys: keys,
        into: into,
        onFile: (_, _) async => files++,
        salvage: salvage,
      );
      for (final row in into.rows()) {
        expect(row.body, startsWith('{"note":"xxx'));
      }
      expect(into.count + loss.rows, 30);
      if (loss.files case final lost?) expect(files + lost, 2);
      return 'restored ${into.count} and $files';
    } on BackupException catch (error) {
      return error.problem.name;
    } finally {
      into.close();
    }
  }

  test('the whole backup restores its 30 records and 2 files', () async {
    expect(await restore(whole), 'restored 30 and 2');
    expect(await restore(whole, salvage: true), 'restored 30 and 2');
  });

  Uint8List damaged(Random r, int i) {
    final bytes = Uint8List.fromList(whole);
    switch (i % 3) {
      case 0:
        final at = r.nextInt(bytes.length);
        bytes[at] ^= 1 << r.nextInt(8);
      case 1:
        return Uint8List.sublistView(bytes, 0, r.nextInt(bytes.length));
      default:
        final at = r.nextInt(bytes.length);
        for (var k = 0; k < 1 + r.nextInt(40) && at + k < bytes.length; k++) {
          bytes[at + k] = r.nextInt(256);
        }
    }
    return bytes;
  }

  test('$cases damaged backups are refused, or restored with every record '
      'and the files lost told', () async {
    final r = Random(99);
    for (var i = 0; i < cases; i++) {
      expect(
        await restore(damaged(r, i)),
        anyOf(
          startsWith('restored 30 and '),
          isIn([for (final p in BackupProblem.values) p.name]),
        ),
        reason: 'case $i',
      );
    }
  }, timeout: scaled);

  test('$cases damaged backups give what is left of them', () async {
    final r = Random(7);
    var saved = 0;
    for (var i = 0; i < cases; i++) {
      final told = await restore(damaged(r, i), salvage: true);
      if (told.startsWith('restored')) saved++;
    }
    // A cut before the first chunk ends, or a header damaged in both
    // places, is all that leaves nothing.
    expect(saved, greaterThan(cases * 3 ~/ 4));
  }, timeout: scaled);

  test('$cases damaged keyrings are read or refused', () {
    final text = keys.keyring.encode();
    final r = Random(11);
    for (var i = 0; i < cases * 10; i++) {
      final at = r.nextInt(text.length);
      final damaged = r.nextBool()
          ? text.substring(0, at)
          : text.substring(0, at) +
                String.fromCharCode(r.nextInt(256)) +
                text.substring(at + 1);
      try {
        Keyring.parse(damaged);
      } on KeyringException {
        // Refused: what a damaged keyring is.
      }
    }
    expect(() => Keyring.parse('[' * 100000), throwsA(isA<KeyringException>()));
  }, timeout: scaled);
}
