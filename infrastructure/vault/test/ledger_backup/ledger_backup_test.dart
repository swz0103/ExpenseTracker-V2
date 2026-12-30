import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:storage/storage.dart';
import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

const password = 'correct horse battery';
final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

Matcher fails(BackupProblem problem) => throwsA(
  isA<BackupException>().having((e) => e.problem, 'problem', problem),
);

/// The backup file split into its magic and frames, for tampering.
List<List<int>> frames(File file) {
  final bytes = file.readAsBytesSync();
  final out = <List<int>>[bytes.sublist(0, 8)];
  var at = 8;
  while (at < bytes.length) {
    final length = ByteData.sublistView(bytes, at, at + 4).getUint32(0);
    out.add(bytes.sublist(at + 4, at + 4 + length));
    at += 4 + length;
  }
  return out;
}

void writeFrames(File file, List<List<int>> parts) {
  final builder = BytesBuilder()..add(parts.first);
  for (final frame in parts.skip(1)) {
    builder
      ..add((ByteData(4)..setUint32(0, frame.length)).buffer.asUint8List())
      ..add(frame);
  }
  file.writeAsBytesSync(builder.toBytes());
}

/// Where frame [n] of [parts] starts in the file, past its length.
int frameStart(List<List<int>> parts, int n) =>
    [for (final p in parts.sublist(1, n)) p.length + 4]
        .fold(8, (a, b) => a + b) +
    4;

/// The records [countingAccept] saw on this isolate: each isolate has its
/// own, so the test's stays 0 when they are seen on a worker.
var acceptedHere = 0;

void countingAccept(String shelf, String id, String body) {
  acceptedHere++;
  if (body == 'not json') throw const FormatException('unreadable');
}

void main() {
  late Directory directory;
  late EncryptedDatabase source;
  late CreatedKeyring keys;
  var stores = 0;

  EncryptedDatabase open() => EncryptedDatabase.open(
    File('${directory.path}/store-${stores++}.db'),
    StorageKey.random(),
  );

  List<(String, String, String)> rowsOf(EncryptedDatabase store) => [
    for (final row in store.rows()) (row.shelf, row.id, row.body),
  ];

  setUpAll(() async {
    keys = await codec.create(password);
  });

  setUp(() {
    directory = Directory.systemTemp.createTempSync('ledger-backup-');
    source = open();
    source.write((w) {
      w.put('account', 'cash', '{"name":"現金","opening":100000}');
      for (var i = 1; i <= 30; i++) {
        w.put('entry', 'e$i', '{"amount":${i * 100},"note":"午餐 $i"}');
      }
    });
    // A changed record keeps its place.
    source.write((w) => w.put('entry', 'e1', '{"amount":1}'));
  });

  tearDown(() {
    source.close();
    directory.deleteSync(recursive: true);
  });

  Future<File> backup({UnlockedKeyring? using, int chunkSize = 7}) async {
    final file = File('${directory.path}/backup-${stores++}.etb');
    await LedgerBackup.write(
      store: source,
      keys: using ?? keys.unlocked,
      file: file,
      backupId: 'b-${stores++}',
      createdAt: DateTime.utc(2026, 10, 3, 12),
      chunkSize: chunkSize,
    );
    return file;
  }

  Future<EncryptedDatabase> restore(
    File file, {
    UnlockedKeyring? using,
    void Function(String shelf, String id, String body)? accept,
  }) async {
    final header = await LedgerBackup.readHeader(file);
    final unlocked =
        using ??
        await codec.unlockWithRecovery(header.keyring, keys.recoveryCode);
    final target = open();
    addTearDown(target.close);
    await LedgerBackup.restore(
      file: file,
      keys: unlocked,
      into: target,
      accept: accept,
    );
    return target;
  }

  test('files ride along and come back by name', () async {
    final box = await FileBox.derive(keys.unlocked, FileBox.receipts);
    final photo = File('${directory.path}/photo.bin')
      ..writeAsBytesSync(
        await box.seal('lunch.etr', List.generate(5000, (i) => i % 251)),
      );
    final file = File('${directory.path}/with-files.etb');
    await LedgerBackup.write(
      store: source,
      keys: keys.unlocked,
      file: file,
      backupId: 'with-files',
      createdAt: DateTime.utc(2026, 10, 3, 12),
      files: {'lunch.etr': photo},
    );
    final header = await LedgerBackup.readHeader(file);
    final unlocked = await codec.unlockWithRecovery(
      header.keyring,
      keys.recoveryCode,
    );
    final target = open();
    addTearDown(target.close);
    final back = <String, List<int>>{};
    await LedgerBackup.restore(
      file: file,
      keys: unlocked,
      into: target,
      onFile: (name, bytes) async => back[name] = bytes,
    );
    expect(back.keys, ['lunch.etr']);
    expect(back['lunch.etr'], photo.readAsBytesSync());
    expect(rowsOf(target), rowsOf(source));
  });

  test('sealed files open only under their own name and ledger', () async {
    final box = await FileBox.derive(keys.unlocked, 'receipts');
    final sealed = await box.seal('a.etr', [1, 2, 3, 4]);
    expect(await box.open('a.etr', sealed), [1, 2, 3, 4]);
    await expectLater(
      box.open('b.etr', sealed),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    final other = await FileBox.derive(
      (await codec.create(password)).unlocked,
      'receipts',
    );
    await expectLater(
      other.open('a.etr', sealed),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    final again = await FileBox.derive(keys.unlocked, 'receipts');
    expect(await again.open('a.etr', sealed), [1, 2, 3, 4]);
  });

  test('a backup carries the book\'s lineage at the end of its id, '
      'so the header keeps its keys', () async {
    expect(source.meta(BookLineage.key), isNull);
    final first = await LedgerBackup.readHeader(await backup());
    // Given with the first backup, and kept for the next.
    final kept = source.meta(BookLineage.key)!;
    expect(first.lineage, kept.toRadixString(36));
    final revision = source.revision;
    final file = await backup();
    expect(source.revision, revision, reason: 'not counted as a change');
    final header = await LedgerBackup.readHeader(file);
    expect(header.lineage, kept.toRadixString(36));
    expect(header.backupId, startsWith('b-'));
    expect(header.toJson().keys, isNot(contains('lineage')));
    // A restore takes none with it: the vault gives the book a new one.
    final restored = await restore(file);
    expect(restored.meta(BookLineage.key), isNull);
    expect(BookLineage.inId('0190c1d2-aaaa-7bbb-8ccc-123456789abc'), isNull);
    expect(BookLineage.inId('x~ABC'), isNull);
    expect(BookLineage.inId('x~1z'), '1z');
    expect(BookLineage.fresh(), inInclusiveRange(0, (1 << 48) - 1));
  });

  test('a backup restores the same records, in order', () async {
    final file = await backup();
    final header = await LedgerBackup.readHeader(file);
    expect(header.rows, source.count);
    expect(header.revision, source.revision);
    expect(header.keyring.id, keys.keyring.id);
    expect(header.createdAt, DateTime.utc(2026, 10, 3, 12));

    final target = await restore(file);
    expect(rowsOf(target), rowsOf(source));
    expect(target.integrityCheck(), 'ok');
    // At the backup's revision (two counted writes in setUp: 2), not the
    // count of chunks written into it.
    expect(header.revision, 2);
    expect(target.revision, 2);
  });

  test('a header with a revision below 0 is refused', () async {
    final file = await backup();
    final original = frames(file);
    final header = String.fromCharCodes(original[1]);
    expect(header, contains('"revision":2'));
    writeFrames(file, [
      original[0],
      header.replaceFirst('"revision":2', '"revision":-1').codeUnits,
      ...original.sublist(2, original.length - 1),
      // Its spare copy says the same.
      header.replaceFirst('"revision":2', '"revision":-1').codeUnits,
    ]);
    await expectLater(
      LedgerBackup.readHeader(file),
      fails(BackupProblem.invalidFormat),
    );
  });

  test('the recovery code opens a backup too', () async {
    final file = await backup();
    final header = await LedgerBackup.readHeader(file);
    final unlocked = await codec.unlockWithRecovery(
      header.keyring,
      keys.recoveryCode,
    );
    final target = await restore(file, using: unlocked);
    expect(target.count, source.count);
  });

  test('a key reset still restores older backups', () async {
    final old = await backup();
    final reset = await keys.unlocked.reset(password: password);
    final renewed = reset.unlocked;
    final fresh = await backup(using: renewed);
    final header = await LedgerBackup.readHeader(fresh);
    expect(header.backupEpoch, 2);
    expect((await restore(old, using: renewed)).count, source.count);
    // The new backup opens with the new recovery code, from its own header.
    final opened = await codec.unlockWithRecovery(
      header.keyring,
      reset.recoveryCode,
    );
    expect((await restore(fresh, using: opened)).count, source.count);
  });

  test('the longest header a valid keyring makes is within '
      'mostHeader, and the reach is the magic, the length and that', () {
    // The longest keyring text Keyring.parse takes, all quotes: each is
    // written into the header as two bytes, the most an ASCII one takes.
    final keyring = '"' * (256 * 1024);
    expect(() => Keyring.parse('$keyring "'), throwsA(isA<KeyringException>()));
    final quoted = utf8.encode(jsonEncode({'keyring': keyring}));
    expect(quoted.length + 1024, lessThan(LedgerBackup.mostHeader));
    expect(LedgerBackup.headerReach, 8 + 4 + LedgerBackup.mostHeader);
  });

  test('the header is read from the start of a backup alone, within its '
      'reach, and a start too short or not a backup is refused', () async {
    final old = await backup();
    final renewed = (await keys.unlocked.reset(password: password)).unlocked;
    final fresh = await backup(using: renewed);
    final bytes = fresh.readAsBytesSync();
    // A keyring with two epochs still fits well inside the reach.
    final headerEnd = 8 + 4 + frames(fresh)[1].length;
    expect(headerEnd, lessThan(LedgerBackup.headerReach));
    final header = LedgerBackup.headerOf(bytes.sublist(0, headerEnd));
    expect(header.backupEpoch, 2);
    expect(header.keyring.id, keys.keyring.id);
    // More than the header, the whole file here, reads the same.
    expect(LedgerBackup.headerOf(old.readAsBytesSync()).backupEpoch, 1);
    expect(
      () => LedgerBackup.headerOf(bytes.sublist(0, headerEnd - 1)),
      fails(BackupProblem.invalidFormat),
    );
    expect(
      () => LedgerBackup.headerOf(bytes.sublist(0, 10)),
      fails(BackupProblem.invalidFormat),
    );
    expect(
      () => LedgerBackup.headerOf('hello, this is not a backup'.codeUnits),
      fails(BackupProblem.invalidFormat),
    );
  });

  test('the first 12 bytes say exactly how far the header goes, '
      'and one longer than mostHeader is refused', () async {
    final file = await backup();
    final bytes = file.readAsBytesSync();
    final end = LedgerBackup.headerExtent(
      bytes.sublist(0, LedgerBackup.headerStart),
    );
    expect(end, 8 + 4 + frames(file)[1].length);
    expect(LedgerBackup.headerOf(bytes.sublist(0, end)).backupEpoch, 1);
    expect(
      () => LedgerBackup.headerExtent(bytes.sublist(0, 11)),
      fails(BackupProblem.invalidFormat),
    );
    final long = [...bytes.sublist(0, 8), 0, 0x10, 0, 1];
    expect(
      () => LedgerBackup.headerExtent(long),
      fails(BackupProblem.invalidFormat),
    );
  });

  test('altered, reordered or truncated backups are refused', () async {
    final file = await backup();
    final original = frames(file);
    expect(original.length, greaterThan(5));

    final flipped = [...original];
    flipped[3] = [...flipped[3]]..[20] ^= 1;
    writeFrames(file, flipped);
    await expectLater(restore(file), fails(BackupProblem.authenticationFailed));

    final swapped = [...original];
    final second = swapped[2];
    swapped[2] = swapped[3];
    swapped[3] = second;
    writeFrames(file, swapped);
    await expectLater(restore(file), fails(BackupProblem.authenticationFailed));

    // Without its last chunk (the spare header is after it).
    writeFrames(file, original.sublist(0, original.length - 2));
    await expectLater(restore(file), fails(BackupProblem.invalidFormat));

    final header = String.fromCharCodes(original[1]);
    final edited = [...original];
    final rows = '"rows":${source.count}';
    edited[1] = header.replaceFirst(rows, '"rows":99999').codeUnits;
    expect(String.fromCharCodes(edited[1]), isNot(header));
    writeFrames(file, edited);
    await expectLater(restore(file), fails(BackupProblem.authenticationFailed));
  });

  test("another ledger's keys and a non-empty target are refused", () async {
    final file = await backup();
    final stranger = await codec.create(password);
    final target = open();
    addTearDown(target.close);
    await expectLater(
      LedgerBackup.restore(file: file, keys: stranger.unlocked, into: target),
      fails(BackupProblem.authenticationFailed),
    );
    await expectLater(
      LedgerBackup.restore(file: file, keys: keys.unlocked, into: source),
      fails(BackupProblem.targetNotEmpty),
    );
  });

  test('a file that is not a backup is refused before any key', () async {
    final file = File('${directory.path}/notes.txt')
      ..writeAsStringSync('hello');
    await expectLater(
      LedgerBackup.readHeader(file),
      fails(BackupProblem.invalidFormat),
    );
  });

  test('a file over 4 GiB is refused before any of it is read', () async {
    expect(LedgerBackup.maxBackupBytes, 4294967296);
    // Sparse: one byte past the limit, taking no room on the disk.
    final file = File('${directory.path}/huge.etbk');
    final handle = file.openSync(mode: FileMode.write);
    handle
      ..setPositionSync(LedgerBackup.maxBackupBytes)
      ..writeByteSync(0)
      ..closeSync();
    await expectLater(
      LedgerBackup.readHeader(file),
      fails(BackupProblem.tooLarge),
    );
  });

  test('a newer format, a tail or an unknown epoch are refused', () async {
    final file = await backup();
    final original = frames(file);
    final header = String.fromCharCodes(original[1]);
    expect(header, contains('"version":6'));
    writeFrames(file, [
      original[0],
      header.replaceFirst('"version":6', '"version":7').codeUnits,
      // Its spare header says the same.
      ...original.sublist(2, original.length - 1),
      header.replaceFirst('"version":6', '"version":7').codeUnits,
    ]);
    await expectLater(
      LedgerBackup.readHeader(file),
      fails(BackupProblem.unsupportedVersion),
    );

    writeFrames(file, [...original, original[2]]);
    await expectLater(restore(file), fails(BackupProblem.invalidFormat));

    final renewed = (await keys.unlocked.reset(password: password)).unlocked;
    final newer = await backup(using: renewed);
    await expectLater(
      restore(newer, using: keys.unlocked),
      fails(BackupProblem.authenticationFailed),
    );
  });

  test('a record the app cannot read fails the restore', () async {
    source.write((w) => w.put('entry', 'broken', 'not json'));
    final file = await backup();
    await expectLater(
      restore(
        file,
        accept: (shelf, id, body) {
          if (body == 'not json') throw const FormatException('unreadable');
        },
      ),
      fails(BackupProblem.invalidContent),
    );
  });

  test('a restore checks and writes its records on a worker, '
      'none on the caller\'s isolate', () async {
    acceptedHere = 0;
    final file = await backup();
    final target = await restore(file, accept: countingAccept);
    expect(rowsOf(target), rowsOf(source));
    expect(acceptedHere, 0);
    // Still seen, there: a record it refuses fails the restore.
    source.write((w) => w.put('entry', 'broken', 'not json'));
    await expectLater(
      restore(await backup(), accept: countingAccept),
      fails(BackupProblem.invalidContent),
    );
    expect(acceptedHere, 0);
  });

  test('an accept that cannot be sent to the worker fails the '
      'restore as a BackupException before anything is read or written; '
      'one over plain values is sent and seen', () async {
    final file = await backup();
    final header = await LedgerBackup.readHeader(file);
    final unlocked = await codec.unlockWithRecovery(
      header.keyring,
      keys.recoveryCode,
    );
    final port = RawReceivePort();
    addTearDown(port.close);
    final target = open();
    addTearDown(target.close);
    await expectLater(
      LedgerBackup.restore(
        file: file,
        keys: unlocked,
        into: target,
        // Holds a port: no isolate message may carry one.
        accept: (shelf, id, body) => port.hashCode,
      ),
      throwsA(
        isA<BackupException>()
            .having((e) => e.problem, 'problem', BackupProblem.invalidContent)
            .having((e) => e.detail, 'detail', 'accept'),
      ),
    );
    expect(target.count, 0);
    expect(target.busyApart, isFalse);
    // Left as it was: a restore into it goes in.
    const refused = 'broken';
    await LedgerBackup.restore(
      file: file,
      keys: unlocked,
      into: target,
      accept: (shelf, id, body) {
        if (id == refused) throw const FormatException('unreadable');
      },
    );
    expect(rowsOf(target), rowsOf(source));
  });

  test('a whole backup verifies; one cut short at a frame, or '
      'checked with another key, does not', () async {
    final file = await backup();
    final header = await LedgerBackup.verify(file, keys.unlocked);
    expect(header.rows, 31);
    // Cut before its spare header, then before its end chunk too: every
    // frame left whole, so only what the end states tells it.
    final cut = File('${directory.path}/cut.etb');
    final parts = frames(file);
    for (final short in [1, 2]) {
      writeFrames(cut, parts.sublist(0, parts.length - short));
      await expectLater(
        LedgerBackup.verify(cut, keys.unlocked),
        fails(BackupProblem.invalidFormat),
      );
    }
    // Nothing after its header.
    writeFrames(cut, parts.sublist(0, 2));
    await expectLater(
      LedgerBackup.verify(cut, keys.unlocked),
      fails(BackupProblem.invalidFormat),
    );
    // Cut inside a frame, as a write cut short by a power cut.
    final bytes = file.readAsBytesSync();
    cut.writeAsBytesSync(bytes.sublist(0, bytes.length - 10));
    await expectLater(
      LedgerBackup.verify(cut, keys.unlocked),
      fails(BackupProblem.invalidFormat),
    );
    // One bit of a chunk in its middle: its end alone would not tell.
    cut.writeAsBytesSync([...bytes]..[frameStart(parts, 4) + 40] ^= 1);
    await expectLater(
      LedgerBackup.verify(cut, keys.unlocked),
      fails(BackupProblem.authenticationFailed),
    );
    final other = await codec.create(password);
    await expectLater(
      LedgerBackup.verify(file, other.unlocked),
      fails(BackupProblem.authenticationFailed),
    );
  });

  test('a file is settled on the disk by a flush of a file opened '
      'on it (fsync), not by its sink alone', () async {
    final file = File('${directory.path}/settled.etb')..writeAsStringSync('x');
    final flushed = <String>[];
    await LedgerBackup.settle(_Watched(file.path, flushed));
    expect(flushed, [file.path]);
    expect(file.readAsStringSync(), 'x');
    // The backup is settled before it is handed back to be renamed.
    final source = File('lib/src/ledger_backup/ledger_backup.dart')
        .readAsStringSync();
    final settling = source.substring(
      source.indexOf('  Future<void> settled() async {'),
      source.indexOf('/// Reads length-prefixed frames'),
    );
    expect(settling, contains('    await LedgerBackup.settle(written);\n'));
    // Every file written is settled before the headers are handed back.
    final writing = source.substring(
      source.indexOf(' _framesOf({'),
      source.indexOf('static Future<int> _sealRows('),
    );
    expect(
      writing,
      contains('      await sealer.settled();\n    }\n    return headers;'),
    );
  });
}

/// A file whose handles note in [flushed] each flush asked of them.
final class _Watched implements File {
  _Watched(String path, this.flushed) : _file = File(path);

  final File _file;
  final List<String> flushed;

  @override
  String get path => _file.path;

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async =>
      _Flushes(await _file.open(mode: mode), () => flushed.add(path));

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

final class _Flushes implements RandomAccessFile {
  _Flushes(this._handle, this._flushed);

  final RandomAccessFile _handle;
  final void Function() _flushed;

  @override
  Future<RandomAccessFile> flush() async {
    await _handle.flush();
    _flushed();
    return this;
  }

  @override
  Future<void> close() => _handle.close();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
