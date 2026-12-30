import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

/// `test/fixtures/backup_parcel/`: a backup left in the outbox
/// (`base.etbk`) naming three photos (`photos.txt`), two of them there and
/// one gone, and the file the background job delivers of it
/// (`whole.etbk`). BackupParcelTest.kt holds the job to those bytes; this
/// holds the app to reading them, so the two sides never drift apart. The
/// recovery code beside them is a made-up book's, for the reader that does
/// without the app (tooling/backup_reader).
///
/// `MAKE_PARCEL=1` writes the files anew.
const _fixture = 'test/fixtures/backup_parcel';
const _passphrase = 'fixture passphrase';
final _codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

void main() {
  test('what the background job delivers restores: the records, and the '
      'photos still there', () async {
    final whole = File('$_fixture/whole.etbk');
    final header = await LedgerBackup.readHeader(whole);
    final keys = await _codec.unlockWithPassphrase(header.keyring, _passphrase);
    final directory = Directory.systemTemp.createTempSync('parcel-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final into = EncryptedDatabase.open(
      File('${directory.path}/s.db'),
      StorageKey.random(),
    );
    addTearDown(into.close);
    final photos = <String, List<int>>{};
    final loss = await LedgerBackup.restore(
      file: whole,
      keys: keys,
      into: into,
      onFile: (name, bytes) async => photos[name] = bytes,
    );
    expect(into.count, 3);
    expect(loss.isNone, isTrue);
    expect(photos, {
      for (final name in ['p1.etr', 'p2.etr'])
        name: File('$_fixture/$name').readAsBytesSync(),
    });
  });

  test('writes the files', () async {
    final directory = Directory.systemTemp.createTempSync('parcel-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final store = EncryptedDatabase.open(
      File('${directory.path}/s.db'),
      StorageKey.random(),
    );
    addTearDown(store.close);
    store.write((w) {
      for (var i = 1; i <= 3; i++) {
        w.put('entry', 'e$i', '{"id":"e$i","amount":$i}');
      }
    });
    final created = await _codec.create('a password never carried');
    final keys = await created.unlocked.setPassphrase(_passphrase);
    final box = await FileBox.derive(keys, FileBox.receipts);
    final sealed = {
      'p1.etr': await box.seal('p1.etr', List.filled(300, 1)),
      'gone.etr': await box.seal('gone.etr', List.filled(5, 2)),
      'p2.etr': await box.seal('p2.etr', List.filled(41, 3)),
    };
    final base = File('$_fixture/base.etbk');
    await LedgerBackup.writeAll(
      store: store,
      keys: keys,
      targets: [
        BackupTarget(
          file: base,
          backupId: 'parcel',
          files: {
            for (final MapEntry(:key, :value) in sealed.entries)
              key: File('${directory.path}/$key')..writeAsBytesSync(value),
          },
          filesLater: true,
        ),
      ],
      createdAt: DateTime.utc(2026, 12, 30),
      chunkSize: 2,
    );
    final whole = BytesBuilder()..add(base.readAsBytesSync());
    for (final MapEntry(:key, :value) in sealed.entries) {
      final there = key == 'gone.etr' ? Uint8List(0) : value;
      whole
        ..add((ByteData(4)..setUint32(0, there.length)).buffer.asUint8List())
        ..add(there);
      if (there.isNotEmpty) File('$_fixture/$key').writeAsBytesSync(there);
    }
    File('$_fixture/whole.etbk').writeAsBytesSync(whole.takeBytes());
    File('$_fixture/photos.txt').writeAsStringSync(
      [
        for (final MapEntry(:key, :value) in sealed.entries)
          '$key ${value.length}\n',
      ].join(),
    );
    File('$_fixture/recovery.txt').writeAsStringSync(created.recoveryCode);
  }, skip: Platform.environment['MAKE_PARCEL'] == null);
}
