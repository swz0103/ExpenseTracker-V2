import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:storage/storage.dart';
import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

/// The header and every chunk of [file], opened with [keys], as a reader
/// made without this app would; and the frames left in the plain after
/// the last chunk (version 6).
Future<(Map<String, Object?>, List<Object?>, List<Uint8List>)> opened(
  File file,
  UnlockedKeyring keys,
) async {
  final bytes = file.readAsBytesSync();
  final frames = <Uint8List>[];
  var at = 8;
  while (at < bytes.length) {
    final length = ByteData.sublistView(bytes, at, at + 4).getUint32(0);
    frames.add(bytes.sublist(at + 4, at + 4 + length));
    at += 4 + length;
  }
  final header = jsonDecode(utf8.decode(frames.first)) as Map<String, Object?>;
  final digest = (await Sha256().hash(frames.first)).bytes;
  final key = SecretKey(keys.backupKey(header['backupEpoch']! as int));
  final chunks = <Object?>[];
  final spare = frames.indexWhere((f) => '$f' == '${frames.first}', 1);
  final sealed = frames.sublist(1, spare == -1 ? null : spare);
  for (final (i, frame) in sealed.indexed) {
    final plain = await AesGcm.with256bits().decrypt(
      SecretBox(
        frame.sublist(12, frame.length - 16),
        nonce: frame.sublist(0, 12),
        mac: Mac(frame.sublist(frame.length - 16)),
      ),
      secretKey: key,
      aad: [
        ...ascii.encode('ETV2BK/3/'),
        ...digest,
        ...(ByteData(4)..setUint32(0, i + 1)).buffer.asUint8List(),
      ],
    );
    chunks.add(jsonDecode(utf8.decode(gzip.decode(plain))));
  }
  return (header, chunks, frames.sublist(1 + sealed.length));
}

/// A backup read a page at a time, and written to several files from one
/// read; and one written by an older version still restores.
void main() {
  late Directory directory;
  late UnlockedKeyring keys;
  final fixture = File('test/ledger_backup/fixtures/v5-whole.etbk');
  var n = 0;

  EncryptedDatabase open() => EncryptedDatabase.open(
    File('${directory.path}/store-${n++}.db'),
    StorageKey.random(),
  );

  setUpAll(() async {
    final header = await LedgerBackup.readHeader(fixture);
    keys = await codec.unlockWithPassphrase(
      header.keyring,
      'fixture passphrase',
    );
  });
  setUp(() => directory = Directory.systemTemp.createTempSync('paged-'));
  tearDown(() => directory.deleteSync(recursive: true));

  /// The records the fixture was written from, as they were kept.
  EncryptedDatabase fixtureBook() => open()
    ..write((w) {
      w.put('account', 'cash', '{"id":"cash","name":"現金"}');
      for (var i = 1; i <= 7; i++) {
        w.put('entry', 'e$i', '{"amount":${i * 100},"note":"午餐 $i"}');
      }
      w.put('category', 'food', '{"id":"food","name":"飲食"}');
    })
    ..write(
      (w) => w.setMeta(EncryptedDatabase.bookVersionKey, 3),
      counts: false,
    );

  test('a backup written by an older version, the book read whole, still '
      'restores', () async {
    // Written by the format code as it was before (the records read in
    // one read, then sealed): nine records in chunks of three, the
    // book's version 3, one photo.
    final header = await LedgerBackup.readHeader(fixture);
    expect(header.version, 5);
    expect(header.rows, 9);
    final into = open();
    addTearDown(into.close);
    final files = <String, List<int>>{};
    await LedgerBackup.restore(
      file: fixture,
      keys: keys,
      into: into,
      onFile: (name, bytes) async => files[name] = bytes,
    );
    expect(
      [for (final r in into.rows()) r.id],
      ['cash', 'e1', 'e2', 'e3', 'e4', 'e5', 'e6', 'e7', 'food'],
    );
    expect(into.row('entry', 'e3')?.body, '{"amount":300,"note":"午餐 3"}');
    expect(into.meta(EncryptedDatabase.bookVersionKey), 3);
    expect(into.revision, 1);
    expect(files, {
      'r1.etr': [5, 6, 7, 8],
    });
  });

  test('a backup holds the chunks of records an older version wrote; its '
      'last chunk names the files, which follow a spare header', () async {
    final store = fixtureBook();
    addTearDown(store.close);
    final box = await FileBox.derive(keys, FileBox.receipts);
    final photo = File('${directory.path}/r1.etr')
      ..writeAsBytesSync(await box.seal('r1.etr', [5, 6, 7, 8]));
    final file = File('${directory.path}/now.etbk');
    await LedgerBackup.write(
      store: store,
      keys: keys,
      file: file,
      backupId: 'fixture',
      createdAt: DateTime.utc(2026, 12, 15, 9),
      chunkSize: 3,
      files: {'r1.etr': photo},
    );
    final (before, beforeChunks, _) = await opened(fixture, keys);
    final (now, nowChunks, plain) = await opened(file, keys);
    // The header: the same keys and facts of the book; only the book's
    // lineage, at the end of the id, is its own.
    expect(now.keys, before.keys);
    expect(now['version'], 6);
    for (final key in ['rows', 'revision', 'book', 'layout', 'createdAt']) {
      expect(now[key], before[key], reason: key);
    }
    expect('${now['backupId']}', startsWith('fixture~'));
    // Nine records in three chunks, the same as before, then the totals;
    // the magic, nonce and tag of a sealed file add 34 to its 4 bytes.
    expect(nowChunks.sublist(0, 3), beforeChunks.sublist(0, 3));
    expect(nowChunks.sublist(3), [
      {
        'type': 'end',
        'chunks': 3,
        'rows': 9,
        'files': [
          ['r1.etr', 38],
        ],
      },
    ]);
    // The spare header, and the photo as it is kept.
    expect(plain, hasLength(2));
    expect(jsonDecode(utf8.decode(plain.first)), now);
    expect(plain.last, photo.readAsBytesSync());
  });

  test('a file an older version cut into pieces comes back whole', () async {
    // Nine records, and two photos sealed again in pieces of 1,500 bytes:
    // 5,034 bytes in four, 37 in one.
    final pieces = File('test/ledger_backup/fixtures/v5-pieces.etbk');
    final header = await LedgerBackup.readHeader(pieces);
    expect(header.version, 5);
    final own = await codec.unlockWithPassphrase(
      header.keyring,
      'fixture passphrase',
    );
    final into = open();
    addTearDown(into.close);
    final files = <String, List<int>>{};
    final loss = await LedgerBackup.restore(
      file: pieces,
      keys: own,
      into: into,
      onFile: (name, bytes) async => files[name] = bytes,
    );
    expect(loss.isNone, isTrue);
    expect(into.count, 9);
    expect(files.map((name, bytes) => MapEntry(name, bytes.length)), {
      'big.etr': 5034,
      'small.etr': 37,
    });
    final box = await FileBox.derive(own, FileBox.receipts);
    for (final MapEntry(:key, :value) in files.entries) {
      expect(await box.opens(key, value), isTrue, reason: key);
    }
  });

  test('records across pages are cut into chunks as before, and come '
      'back whole and in order', () async {
    final store = open();
    addTearDown(store.close);
    store.write((w) {
      for (var i = 0; i < 2500; i++) {
        w.put('entry', 'e$i', '{"n":$i}');
      }
    });
    final file = File('${directory.path}/many.etbk');
    final header = await LedgerBackup.write(
      store: store,
      keys: keys,
      file: file,
      backupId: 'b',
      createdAt: DateTime.utc(2026, 12, 15),
      chunkSize: 300,
    );
    expect(header.rows, 2500);
    final (_, chunks, _) = await opened(file, keys);
    // Pages of 1,000 read, chunks of 300 made across them: nine chunks,
    // the last of 100, then the totals.
    expect(
      [
        for (final c in chunks.cast<Map<String, Object?>>())
          if (c['type'] == 'rows') (c['items']! as List).length,
      ],
      [...List.filled(8, 300), 100],
    );
    expect(chunks.last, {
      'type': 'end',
      'chunks': 9,
      'rows': 2500,
      'files': <Object?>[],
    });
    final into = open();
    addTearDown(into.close);
    await LedgerBackup.restore(file: file, keys: keys, into: into);
    expect(
      [for (final r in into.rows()) r.id],
      [for (var i = 0; i < 2500; i++) 'e$i'],
    );
  });

  test('a last chunk that counts the chunks or the records wrong is '
      'refused, though it opens', () async {
    final store = fixtureBook();
    addTearDown(store.close);
    final file = File('${directory.path}/right.etbk');
    await LedgerBackup.write(
      store: store,
      keys: keys,
      file: file,
      backupId: 'b',
      createdAt: DateTime.utc(2026, 12, 15),
      chunkSize: 3,
    );
    final bytes = file.readAsBytesSync();
    final frames = <Uint8List>[];
    for (var at = 8; at < bytes.length;) {
      final length = ByteData.sublistView(bytes, at, at + 4).getUint32(0);
      frames.add(bytes.sublist(at + 4, at + 4 + length));
      at += 4 + length;
    }
    final (header, chunks, _) = await opened(file, keys);
    final end = chunks.last! as Map<String, Object?>;
    Future<File> ending(Map<String, Object?> changed) async {
      final box = await AesGcm.with256bits().encrypt(
        gzip.encode(utf8.encode(jsonEncode({...end, ...changed}))),
        secretKey: SecretKey(keys.backupKey(header['backupEpoch']! as int)),
        aad: [
          ...ascii.encode('ETV2BK/3/'),
          ...(await Sha256().hash(frames.first)).bytes,
          ...(ByteData(4)..setUint32(0, chunks.length)).buffer.asUint8List(),
        ],
      );
      final out = BytesBuilder()..add(bytes.sublist(0, 8));
      for (final frame in [
        ...frames.take(chunks.length),
        box.concatenation(),
        // The spare header.
        frames.first,
      ]) {
        out
          ..add((ByteData(4)..setUint32(0, frame.length)).buffer.asUint8List())
          ..add(frame);
      }
      return File('${directory.path}/ending.etbk')
        ..writeAsBytesSync(out.toBytes());
    }

    await LedgerBackup.verify(await ending(const {}), keys);
    for (final changed in [
      {'chunks': (end['chunks']! as int) + 1},
      {'rows': (end['rows']! as int) + 1},
    ]) {
      await expectLater(
        LedgerBackup.verify(await ending(changed), keys),
        throwsA(
          isA<BackupException>().having(
            (e) => e.problem,
            'problem',
            BackupProblem.invalidFormat,
          ),
        ),
        reason: '$changed',
      );
    }
  });

  test('several files from one read: each sealed under its own header, '
      'each with its own photos, the same records in each', () async {
    final store = fixtureBook();
    addTearDown(store.close);
    final box = await FileBox.derive(keys, FileBox.receipts);
    final photo = File('${directory.path}/r1.etr')
      ..writeAsBytesSync(await box.seal('r1.etr', [5, 6, 7, 8]));
    final withPhotos = File('${directory.path}/with.etbk');
    final without = File('${directory.path}/without.etbk');
    final headers = await LedgerBackup.writeAll(
      store: store,
      keys: keys,
      targets: [
        BackupTarget(
          file: withPhotos,
          backupId: 'one',
          files: {'r1.etr': photo},
        ),
        BackupTarget(file: without, backupId: 'two'),
      ],
      createdAt: DateTime.utc(2026, 12, 15),
    );
    expect(
      [for (final h in headers) h.backupId.split('~').first],
      ['one', 'two'],
    );
    expect(headers.map((h) => h.revision).toSet(), {1});
    for (final (file, photos) in [(withPhotos, 1), (without, 0)]) {
      final header = await LedgerBackup.verify(file, keys);
      expect(header.rows, 9);
      final into = open();
      addTearDown(into.close);
      final files = <String>[];
      await LedgerBackup.restore(
        file: file,
        keys: keys,
        into: into,
        onFile: (name, _) async => files.add(name),
      );
      expect(into.count, 9);
      expect(files, hasLength(photos));
    }
    // Each sealed under its own header: the totals, the same text, are
    // not the same bytes.
    final ends = [
      for (final file in [withPhotos, without])
        file.readAsBytesSync().sublist(file.lengthSync() - 16),
    ];
    expect(ends.first, isNot(ends.last));
  });

  test('prices fetched and saves made while a backup reads never wait for '
      'it, and the backup is the book as it began', () async {
    final store = open();
    addTearDown(store.close);
    store.write((w) {
      for (var i = 0; i < 5000; i++) {
        w.put('entry', 'e$i', '{"n":$i}');
      }
    });
    final file = File('${directory.path}/busy.etbk');
    var done = false;
    final writing = LedgerBackup.write(
      store: store,
      keys: keys,
      file: file,
      backupId: 'b',
      createdAt: DateTime.utc(2026, 12, 15),
    ).whenComplete(() => done = true);
    var made = 0;
    var held = false;
    while (!done) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      held = held || store.busyApart;
      // As refreshMarket writes prices (counts: false), and a save.
      store
        ..write((w) => w.put('price', 'p$made', '{}'), counts: false)
        ..write((w) => w.put('entry', 'e${4999 - made}', '{"saved":$made}'));
      made++;
    }
    final header = await writing;
    expect(held, isFalse, reason: 'the store is never held');
    expect(made, greaterThan(0));
    expect((header.revision, header.rows), (1, 5000));
    final into = open();
    addTearDown(into.close);
    await LedgerBackup.restore(file: file, keys: keys, into: into);
    expect(
      [for (final r in into.rows()) '${r.id} ${r.body}'],
      [for (var i = 0; i < 5000; i++) 'e$i {"n":$i}'],
    );
  });
}
