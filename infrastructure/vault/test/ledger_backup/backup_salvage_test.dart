import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:storage/storage.dart';
import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

Matcher fails(BackupProblem problem) => throwsA(
  isA<BackupException>().having((e) => e.problem, 'problem', problem),
);

/// The frames of [file], after its magic.
List<Uint8List> frames(File file) {
  final bytes = file.readAsBytesSync();
  final out = <Uint8List>[];
  for (var at = 8; at < bytes.length;) {
    final length = ByteData.sublistView(bytes, at, at + 4).getUint32(0);
    out.add(Uint8List.fromList(bytes.sublist(at + 4, at + 4 + length)));
    at += 4 + length;
  }
  return out;
}

/// What a damaged backup still gives: a file read ten years on, off a
/// card that lost a few bytes, must not cost the whole book.
void main() {
  late Directory directory;
  late CreatedKeyring keys;
  late FileBox box;
  late File file;
  var n = 0;

  EncryptedDatabase open() {
    final store = EncryptedDatabase.open(
      File('${directory.path}/store-${n++}.db'),
      StorageKey.random(),
    );
    addTearDown(store.close);
    return store;
  }

  setUpAll(() async {
    keys = await codec.create('correct horse battery');
    box = await FileBox.derive(keys.unlocked, FileBox.receipts);
  });

  // Ten records in chunks of three, then two photos: the frames are the
  // header (0), four of records (1 to 4), the last chunk (5), the spare
  // header (6) and the photos (7 and 8).
  const first = 0;
  const last = 5;
  const spare = 6;
  const photo1 = 7;
  const photo2 = 8;
  setUp(() async {
    directory = Directory.systemTemp.createTempSync('salvage-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final store = open()
      ..write((w) {
        for (var i = 0; i < 10; i++) {
          w.put('entry', 'e$i', '{"amount":$i}');
        }
      });
    file = File('${directory.path}/b.etbk');
    await LedgerBackup.write(
      store: store,
      keys: keys.unlocked,
      file: file,
      backupId: 'b',
      createdAt: DateTime.utc(2026, 12, 30),
      chunkSize: 3,
      files: {
        for (final name in ['p1.etr', 'p2.etr'])
          name: File('${directory.path}/$name')
            ..writeAsBytesSync(await box.seal(name, utf8.encode(name))),
      },
    );
    expect(frames(file), hasLength(photo2 + 1));
  });

  /// [file] with [change] made to its frames.
  void rewrite(void Function(List<Uint8List> parts) change) {
    final parts = frames(file);
    change(parts);
    final out = BytesBuilder()..add(ascii.encode('ETV2BK3\n'));
    for (final part in parts) {
      out
        ..add((ByteData(4)..setUint32(0, part.length)).buffer.asUint8List())
        ..add(part);
    }
    file.writeAsBytesSync(out.toBytes());
  }

  /// Flips one bit in the middle of frame [at].
  void damage(int at) =>
      rewrite((parts) => parts[at][parts[at].length ~/ 2] ^= 1);

  /// What restoring [file] gives: the records, the photos and the loss.
  Future<(List<String>, Set<String>, BackupLoss)> restored({
    bool salvage = true,
    void Function(String, String, String)? accept,
  }) async {
    final into = open();
    final photos = <String>{};
    final loss = await LedgerBackup.restore(
      file: file,
      keys: keys.unlocked,
      into: into,
      accept: accept,
      onFile: (name, _) async => photos.add(name),
      salvage: salvage,
    );
    return ([for (final r in into.rows()) r.id], photos, loss);
  }

  test('a damaged chunk costs its own records and no other, once asked to '
      'save the rest; else the restore fails', () async {
    damage(2);
    await expectLater(
      restored(salvage: false),
      fails(BackupProblem.authenticationFailed),
    );
    final (rows, photos, loss) = await restored();
    expect(rows, ['e0', 'e1', 'e2', 'e6', 'e7', 'e8', 'e9']);
    expect(photos, {'p1.etr', 'p2.etr'});
    expect((loss.rows, loss.files), (3, 0));
    expect(loss.isNone, isFalse);
  });

  test('a damaged photo is left out and told, and keeps nothing else from '
      'being restored', () async {
    damage(photo1);
    final (rows, photos, loss) = await restored(salvage: false);
    expect(rows, hasLength(10));
    expect(photos, {'p2.etr'});
    expect((loss.rows, loss.files), (0, 1));
  });

  test('a photo whose first bytes are damaged, no sealed file any more, is '
      'left out and told like any other', () async {
    rewrite((parts) => parts[photo1][0] ^= 1);
    final (rows, photos, loss) = await restored(salvage: false);
    expect(rows, hasLength(10));
    expect(photos, {'p2.etr'});
    expect((loss.rows, loss.files), (0, 1));
  });

  test('a photo of another length than stated does not pass the check made '
      'once a backup is written', () async {
    await LedgerBackup.verify(file, keys.unlocked);
    rewrite((parts) => parts[photo1] = parts[photo1].sublist(1));
    await expectLater(
      LedgerBackup.verify(file, keys.unlocked),
      fails(BackupProblem.invalidFormat),
    );
  });

  test('photos cut off the end are told as lost', () async {
    rewrite((parts) => parts.removeRange(photo1, photo2 + 1));
    var (rows, photos, loss) = await restored(salvage: false);
    expect(rows, hasLength(10));
    expect((loss.rows, loss.files), (0, 2));
    // Cut inside the first of them.
    final bytes = file.readAsBytesSync();
    file.writeAsBytesSync([...bytes, 0, 0, 0, 40, 1, 2, 3]);
    (rows, photos, loss) = await restored(salvage: false);
    expect(rows, hasLength(10));
    expect(photos, isEmpty);
    expect((loss.rows, loss.files), (0, 2));
  });

  test('a photo gone before the backup was delivered, an empty frame, is '
      'no damage', () async {
    rewrite((parts) => parts[photo1] = Uint8List(0));
    final (_, photos, loss) = await restored(salvage: false);
    expect(photos, {'p2.etr'});
    expect(loss.isNone, isTrue);
  });

  test('a frame after the last photo is refused', () async {
    rewrite((parts) => parts.add(parts[photo2]));
    await expectLater(
      restored(salvage: false),
      fails(BackupProblem.invalidFormat),
    );
    final (rows, photos, loss) = await restored();
    expect((rows.length, photos.length, loss.isNone), (10, 2, true));
  });

  test('without its last chunk every record is saved; how many photos '
      'there were is not known', () async {
    damage(last);
    await expectLater(
      restored(salvage: false),
      fails(BackupProblem.authenticationFailed),
    );
    final (rows, photos, loss) = await restored();
    expect(rows, hasLength(10));
    expect(photos, isEmpty);
    expect((loss.rows, loss.files), (0, null));
    expect(loss.isNone, isFalse);
  });

  test('a header that cannot be read is read from its spare copy, and the '
      'backup restores whole', () async {
    rewrite((parts) => parts[first][3] = 0);
    expect((await LedgerBackup.readHeader(file)).rows, 10);
    final (rows, photos, loss) = await restored(salvage: false);
    expect((rows.length, photos.length, loss.isNone), (10, 2, true));
    // A version that reads as a later one.
    rewrite((parts) {
      parts[first] = utf8.encode(
        utf8.decode(parts[spare]).replaceFirst('"version":6', '"version":7'),
      );
    });
    expect((await LedgerBackup.readHeader(file)).version, 6);
  });

  test('a header damaged where it still reads as one: refused, for the '
      'screen showed what it says; saved by the spare copy', () async {
    expect(await LedgerBackup.spareHeader(file), isNull);
    rewrite((parts) {
      parts[first] = utf8.encode(
        utf8.decode(parts[first]).replaceFirst('"rows":10', '"rows":12'),
      );
    });
    expect((await LedgerBackup.readHeader(file)).rows, 12);
    expect((await LedgerBackup.spareHeader(file))?.rows, 10);
    await expectLater(
      restored(salvage: false),
      fails(BackupProblem.authenticationFailed),
    );
    final (rows, photos, loss) = await restored();
    expect((rows.length, photos.length, loss.isNone), (10, 2, true));
  });

  test('a damaged spare copy costs nothing', () async {
    damage(spare);
    final (rows, photos, loss) = await restored(salvage: false);
    expect((rows.length, photos.length, loss.isNone), (10, 2, true));
  });

  test('a damaged length costs all after it', () async {
    final parts = frames(file);
    // The length of the third chunk of records: past the end of the file.
    var at = 8;
    for (final part in parts.take(3)) {
      at += 4 + part.length;
    }
    file.writeAsBytesSync(file.readAsBytesSync()..[at + 1] = 0x10);
    await expectLater(
      restored(salvage: false),
      fails(BackupProblem.invalidFormat),
    );
    final (rows, photos, loss) = await restored();
    expect(rows, ['e0', 'e1', 'e2', 'e3', 'e4', 'e5']);
    expect(photos, isEmpty);
    expect((loss.rows, loss.files), (4, null));
  });

  // A copy cut short on a card that had set the file's length already ends
  // in zeros: each four of them read as a frame of no bytes, 262144 here.
  test('zeros from a point on cost all after it, and are not read one by '
      'one', () async {
    final bytes = file.readAsBytesSync();
    var at = 8;
    for (final part in frames(file).take(3)) {
      at += 4 + part.length;
    }
    file.writeAsBytesSync([...bytes.sublist(0, at), ...Uint8List(1 << 20)]);
    await expectLater(
      restored(salvage: false),
      fails(BackupProblem.invalidFormat),
    );
    final (rows, photos, loss) = await restored();
    expect(rows, ['e0', 'e1', 'e2', 'e3', 'e4', 'e5']);
    expect(photos, isEmpty);
    expect((loss.rows, loss.files), (4, null));
    expect(await LedgerBackup.spareHeader(file), isNull);
  }, timeout: const Timeout(Duration(seconds: 15)));

  test('a header longer than any can be is not read as one', () async {
    // Spaces after the text are still JSON.
    List<int> padded(List<int> header, int length) => [
      ...header,
      ...List.filled(length - header.length, 0x20),
    ];
    final header = frames(file)[first];
    expect(
      BackupHeader.parse(padded(header, LedgerBackup.mostHeader)).rows,
      10,
    );
    final over = padded(header, LedgerBackup.mostHeader + 1);
    expect(() => BackupHeader.parse(over), fails(BackupProblem.invalidFormat));
    rewrite((parts) => parts[first] = Uint8List.fromList(over));
    await expectLater(
      LedgerBackup.readHeader(file),
      fails(BackupProblem.invalidFormat),
    );
  });

  test('a record the app cannot read is left out and told', () async {
    const refused = 'e4';
    void accept(String shelf, String id, String body) {
      if (id == refused) throw const FormatException('unreadable');
    }

    await expectLater(
      restored(salvage: false, accept: accept),
      fails(BackupProblem.invalidContent),
    );
    final (rows, _, loss) = await restored(accept: accept);
    expect(rows, hasLength(9));
    expect((loss.rows, loss.files), (1, 0));
  });

  test('a backup with no record left to read is refused all the same, and '
      'so is one of other keys', () async {
    for (var i = 1; i <= 4; i++) {
      damage(i);
    }
    await expectLater(restored(), fails(BackupProblem.authenticationFailed));
    final others = await codec.create('correct horse battery');
    await expectLater(
      LedgerBackup.restore(
        file: file,
        keys: others.unlocked,
        into: open(),
        salvage: true,
      ),
      fails(BackupProblem.authenticationFailed),
    );
  });

  test('a file of an older version missing a piece is left out and told; '
      'the others come back whole', () async {
    // The header, three chunks of records, big.etr in four pieces (4 to
    // 7), small.etr (8), the last chunk.
    File('test/ledger_backup/fixtures/v5-pieces.etbk').copySync(file.path);
    final own = await codec.unlockWithPassphrase(
      (await LedgerBackup.readHeader(file)).keyring,
      'fixture passphrase',
    );
    final whole = file.readAsBytesSync();
    for (final piece in [4, 5, 7]) {
      file.writeAsBytesSync(whole);
      damage(piece);
      final into = open();
      final photos = <String>[];
      final loss = await LedgerBackup.restore(
        file: file,
        keys: own,
        into: into,
        onFile: (name, _) async => photos.add(name),
        salvage: true,
      );
      expect(into.count, 9);
      expect(photos, ['small.etr'], reason: 'piece $piece');
      expect((loss.rows, loss.files), (0, 1), reason: 'piece $piece');
    }
  });

  test('files left for later are added at the end by their lengths, and '
      'the backup is then as one written with them', () async {
    final store = open()..write((w) => w.put('entry', 'e1', '{}'));
    final sources = {
      for (final name in ['p1.etr', 'p2.etr'])
        name: File('${directory.path}/$name'),
    };
    final later = File('${directory.path}/later.etbk');
    await LedgerBackup.writeAll(
      store: store,
      keys: keys.unlocked,
      targets: [
        BackupTarget(
          file: later,
          backupId: 'later',
          files: sources,
          filesLater: true,
        ),
      ],
      createdAt: DateTime.utc(2026, 12, 30),
    );
    // Not whole yet, and never taken for it.
    await expectLater(
      LedgerBackup.verify(later, keys.unlocked),
      fails(BackupProblem.invalidFormat),
    );
    for (final source in sources.values) {
      final bytes = source.readAsBytesSync();
      later.writeAsBytesSync([
        ...later.readAsBytesSync(),
        ...(ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List(),
        ...bytes,
      ]);
    }
    expect((await LedgerBackup.verify(later, keys.unlocked)).rows, 1);
    file = later;
    final (rows, photos, loss) = await restored(salvage: false);
    expect((rows.length, photos.length, loss.isNone), (1, 2, true));
  });
}
