import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';

import '../problems.dart';
import 'book_lineage.dart';

/// The authenticated facts about a backup. They are readable before any
/// key is entered, and every chunk is bound to them, so a restore can warn
/// when a backup is older than the ledger it would replace.
///
/// Plain on purpose, every field read before a key is had: [keyring] and
/// [backupEpoch] say which key opens the rest; [createdAt] and [rows] are
/// shown, and [revision] weighed, on the restore screen before a secret
/// is typed; [revision] and the lineage in [backupId] are what Android's
/// background job, which holds no key, keeps a folder's backups by;
/// [layout] refuses a backup this build cannot keep before anything is
/// written. docs/privacy.md says what this shows to one holding the file.
final class BackupHeader {
  const BackupHeader({
    required this.backupId,
    required this.createdAt,
    required this.keyring,
    required this.backupEpoch,
    required this.revision,
    required this.rows,
    this.book,
    this.layout,
    this.version = BackupHeader.current,
  });

  static const format = 'ExpenseTracker-backup';

  /// The version this app writes. 4: the keyring is [Keyring.exported],
  /// without the app password's slot, and a file larger than a chunk is
  /// split over several. 5: the header also carries the book's version
  /// and the store's layout ([book], [layout]). 6: the files beside the
  /// records follow the sealed chunks as they are kept, already sealed
  /// ([FileBox]), after a spare copy of the header.
  static const current = 6;

  /// The versions this app reads: every one it has written since backups
  /// were kept for good (docs/architecture/storage.md). A version is
  /// added when the format changes and never taken out; reading an older
  /// one brings it up to [current].
  static const readable = {3, 4, 5, 6};

  /// The keys of a header of each version: exactly these, no more.
  static const _keys = {
    'format',
    'version',
    'backupId',
    'createdAt',
    'keyring',
    'backupEpoch',
    'revision',
    'rows',
  };
  static const _keysFrom5 = {..._keys, 'book', 'layout'};

  /// The version this backup was written in. A version 3 backup carries
  /// the app password's slot, so it opens with that password too.
  final int version;

  final String backupId;

  /// The history of the book this backup holds ([BookLineage]), carried
  /// at the end of [backupId]; null in one written before it was.
  String? get lineage => BookLineage.inId(backupId);

  final DateTime createdAt;

  /// Wrapped keys only; opening them needs the recovery code or the
  /// backup passphrase (and, in version 3, the app password).
  final Keyring keyring;
  final int backupEpoch;

  /// The ledger's [EncryptedDatabase.revision] when this backup was taken: a later
  /// backup of a changed ledger has a larger one.
  final int revision;

  /// How many records the backup holds.
  final int rows;

  /// The book's version when this backup was taken (what the store kept
  /// under [EncryptedDatabase.bookVersionKey]); null in a backup before
  /// version 5, and for a book that had none. A restore keeps it, so a
  /// book already brought up is not brought up again.
  final int? book;

  /// The store's layout ([EncryptedDatabase.schema]) when this backup was
  /// taken; null in a backup before version 5.
  final int? layout;

  Map<String, Object?> toJson() => {
    'format': format,
    'version': version,
    'backupId': backupId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'keyring': keyring.encode(),
    'backupEpoch': backupEpoch,
    'revision': revision,
    'rows': rows,
    if (version >= 5) ...{'book': book, 'layout': layout},
  };

  /// How every header's text starts, as [toJson] is written: what tells
  /// the spare copy of a header from a sealed frame.
  static final _start = ascii.encode('{"format":"$format"');

  /// Whether [frame] is a header's text, by its start alone.
  static bool looksLike(List<int> frame) {
    if (frame.length < _start.length) return false;
    for (var i = 0; i < _start.length; i++) {
      if (frame[i] != _start[i]) return false;
    }
    return true;
  }

  static BackupHeader parse(List<int> bytes) {
    // Longer than any header is, it is not one: never decoded.
    if (bytes.length > LedgerBackup.mostHeader) {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    if (json is! Map<String, Object?> || json['format'] != format) {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    final version = json['version'];
    if (version is! int || !readable.contains(version)) {
      throw const BackupException(BackupProblem.unsupportedVersion);
    }
    final keys = version >= 5 ? _keysFrom5 : _keys;
    if (json.length != keys.length || !keys.containsAll(json.keys)) {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    final BackupHeader header;
    try {
      header = BackupHeader(
        backupId: json['backupId']! as String,
        createdAt: DateTime.parse(json['createdAt']! as String),
        keyring: Keyring.parse(json['keyring']! as String),
        backupEpoch: json['backupEpoch']! as int,
        revision: json['revision']! as int,
        rows: json['rows']! as int,
        // Version 5: the book's version, null for a book that had none;
        // the layout, always.
        book: json['book'] as int?,
        layout: version >= 5 ? json['layout']! as int : null,
        version: version,
      );
    } on Object {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    // A store's revision only counts up from 0.
    if (header.revision < 0) {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    // From version 4 on the app password never leaves the phone.
    if (version >= 4 && header.keyring.hasPassword) {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    return header;
  }
}

/// Backup format v6: every record of the ledger, then any files kept
/// beside it, such as receipt photos. Written out for a reader made
/// without this app in docs/architecture/backup-format.md.
///
/// File: an 8-byte magic, then length-prefixed frames. Frame 0 is the
/// header in plain JSON. Then come the chunks: each one gzip-compressed
/// JSON sealed with AES-256-GCM under the keyring's backup key; its AAD
/// binds the header digest and the chunk's position, so chunks cannot be
/// swapped, dropped, reordered or moved to another backup. The last chunk
/// states the totals and names each file with its length, so a truncated
/// file is detected.
///
/// After the last chunk, in the plain: the header once more, for a
/// backup whose first one was damaged (every chunk is bound to it); then
/// each file named, as it is kept beside the ledger, sealed already under
/// the keyring's own key and bound to its name ([FileBox]). The files
/// need no key to be put there, so Android's background job adds them as
/// it delivers a backup the app left without ([BackupTarget.filesLater]);
/// one gone by then leaves an empty frame.
///
/// Up to v5 a file was sealed a second time, in chunks of its own before
/// the last one, in pieces each marked `more` but the last.
///
/// No frame is larger than [maxFrame], on writing as on reading, so every
/// backup written can be read: records go into chunks of at most
/// [chunkBytes] of text.
abstract final class LedgerBackup {
  static final _magic = ascii.encode('ETV2BK3\n');

  /// The largest frame a backup may hold.
  static const maxFrame = 64 * 1024 * 1024;

  /// The largest backup file, 4 GiB: one larger is refused before any of
  /// it is read, and a backup that would be larger is not written, so
  /// every backup written can be read.
  static const maxBackupBytes = 4 * 1024 * 1024 * 1024;

  /// The most text (UTF-16 code units) of records one chunk carries: even
  /// were every unit escaped by JSON as six bytes, a chunk stays under
  /// [maxFrame]. A single record larger than that is refused on writing.
  static const chunkBytes = 8 * 1024 * 1024;
  static final _cipher = AesGcm.with256bits();

  /// Writes a backup of [store] to [file]: [writeAll] with one target.
  static Future<BackupHeader> write({
    required EncryptedDatabase store,
    required UnlockedKeyring keys,
    required File file,
    required String backupId,
    required DateTime createdAt,
    int chunkSize = 1000,
    Map<String, File> files = const {},
    int chunkBytes = chunkBytes,
  }) async => (await writeAll(
    store: store,
    keys: keys,
    targets: [BackupTarget(file: file, backupId: backupId, files: files)],
    createdAt: createdAt,
    chunkSize: chunkSize,
    chunkBytes: chunkBytes,
  )).single;

  /// Writes a backup of [store] to each of [targets] from one read of
  /// it: the records are read, made into chunks and
  /// compressed once; each file is sealed under a header of its own
  /// (its own id, the chunks bound to it), and carries its own photos.
  /// The headers, in the order of [targets].
  ///
  /// The records are read a page at a time, each page made into chunks,
  /// compressed, sealed and written before the next is read, so only a
  /// page of them is alive at once, all of
  /// it on a worker isolate ([EncryptedDatabase.readPaged]): the screen
  /// keeps moving and the records never come back to the caller's
  /// isolate. The store is never held: a save goes in at once,
  /// and the backup is still one state of the book, the one the read
  /// began at (a record changed meanwhile is read as it was).
  /// Only a large change made meanwhile has it written again
  /// from the start.
  static Future<List<BackupHeader>> writeAll({
    required EncryptedDatabase store,
    required UnlockedKeyring keys,
    required List<BackupTarget> targets,
    required DateTime createdAt,
    int chunkSize = 1000,
    int chunkBytes = chunkBytes,
  }) async {
    final epoch = keys.currentBackupEpoch;
    // A book made, or kept by a version before lineages, gets one with
    // its first backup; read before the records are.
    BookLineage.ensure(store);
    final lineage = BookLineage.of(store);
    return store.readPaged(
      _framesOf(
        targets: [
          for (final t in targets)
            (
              path: t.file.path,
              backupId: BookLineage.idWith(t.backupId, lineage),
              files: {
                for (final MapEntry(key: name, value: source)
                    in t.files.entries)
                  name: source.path,
              },
              filesLater: t.filesLater,
            ),
        ],
        createdAt: createdAt,
        keyring: keys.keyring.exported,
        epoch: epoch,
        keyBytes: List<int>.of(keys.backupKey(epoch)),
        sizes: (count: chunkSize, text: chunkBytes),
      ),
    );
  }

  /// What the worker does with the book read ([writeAll]): each header,
  /// then every frame of each file. Built from plain values only (no
  /// store, never the keyring: the backup key of [epoch] as bytes), so
  /// the closure sent to the worker carries nothing else. Run again from
  /// the start should the book change while it is read: each file is
  /// written anew.
  static Future<List<BackupHeader>> Function(PagedSnapshot snapshot) _framesOf({
    required List<_Target> targets,
    required DateTime createdAt,
    required Keyring keyring,
    required int epoch,
    required List<int> keyBytes,
    required _Sizes sizes,
  }) => (snapshot) async {
    final headers = [
      for (final t in targets)
        BackupHeader(
          backupId: t.backupId,
          createdAt: createdAt,
          keyring: keyring,
          backupEpoch: epoch,
          revision: snapshot.revision,
          rows: snapshot.count,
          book: snapshot.book,
          layout: snapshot.layout,
        ),
    ];
    final sealers = [
      for (final (i, t) in targets.indexed)
        await _Sealer.open(t, headers[i], SecretKey(keyBytes)),
    ];
    try {
      final rows = await _sealRows(snapshot.pages, sealers, sizes);
      // Never a backup whose records are not those its header counts.
      if (rows != snapshot.count) {
        throw StateError('read other records than the header counts');
      }
      for (final sealer in sealers) {
        await sealer.end(rows);
      }
    } finally {
      for (final sealer in sealers) {
        await sealer.close();
      }
    }
    for (final sealer in sealers) {
      await sealer.settled();
    }
    return headers;
  };

  /// Makes [pages] into chunks of at most `sizes.count` records and
  /// `sizes.text` of their text, each compressed once and sealed into
  /// every one of [sealers], as each fills: a page is let go as soon as
  /// it is gone through. How many records there were.
  static Future<int> _sealRows(
    Iterable<List<StoredRow>> pages,
    List<_Sealer> sealers,
    _Sizes sizes,
  ) async {
    var chunk = <List<String>>[];
    var text = 0;
    var rows = 0;
    Future<void> seal() async {
      final plain = _compressed({'type': 'rows', 'items': chunk});
      for (final sealer in sealers) {
        await sealer.seal(plain);
      }
      chunk = [];
      text = 0;
    }

    for (final page in pages) {
      for (final row in page) {
        final size = row.shelf.length + row.id.length + row.body.length;
        if (chunk.isNotEmpty &&
            (chunk.length >= sizes.count || text + size > sizes.text)) {
          await seal();
        }
        chunk.add([row.shelf, row.id, row.body]);
        text += size;
        rows++;
      }
    }
    if (chunk.isNotEmpty) await seal();
    return rows;
  }

  /// [chunk] as a sealed frame holds it before sealing: JSON, gzipped.
  static List<int> _compressed(Map<String, Object?> chunk) =>
      gzip.encode(utf8.encode(jsonEncode(chunk)));

  /// Waits until [file] is on the disk, not only handed to the phone's
  /// system: a backup is renamed into place right after it is
  /// written, and a power cut could otherwise keep the new name over
  /// bytes never written. A file's sink only hands its bytes over; the
  /// flush of a file opened on it asks the disk (fsync). The folder is
  /// not flushed after the rename (storage's `syncFolder` could): a
  /// rename lost with the power leaves the backup before it, whole.
  static Future<void> settle(File file) async {
    final handle = await file.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  /// Reads the whole of [file], just written, before an older backup is
  /// let go for it: every chunk opens with [keys], the records in them
  /// are as many as its header and its end state, and each file named is
  /// there at its length. On a worker, so the screen keeps moving. Its
  /// header; throws [BackupException] when it is not a whole backup sealed
  /// with [keys].
  static Future<BackupHeader> verify(File file, UnlockedKeyring keys) async {
    final header = await readHeader(file);
    final keyBytes = _keyOf(header, keys);
    final path = file.path;
    await Isolate.run(() => _verified(File(path), keyBytes));
    return header;
  }

  static Future<void> _verified(File file, Uint8List keyBytes) async {
    final reader = await _FrameReader.open(file);
    try {
      final headerBytes = (await reader.next())!;
      final key = SecretKey(keyBytes);
      final digest = await _digestOf(headerBytes);
      final tally = _Tally();
      var spare = false;
      for (
        var frame = await reader.next();
        frame != null;
        frame = await reader.next()
      ) {
        if (tally.end case final end? when end.named != null) {
          if (!spare && !_FrameReader._same(frame, headerBytes)) {
            throw const BackupException(BackupProblem.invalidFormat, 'spare');
          }
          spare = true;
          tally.apart(frame);
          continue;
        }
        tally.chunk(await _open(frame, key, _aad(digest, tally.chunks + 1)));
      }
      tally
        ..check(BackupHeader.parse(headerBytes))
        ..checkApart();
    } finally {
      await reader.close();
    }
  }

  /// Reads the header without any key, for choosing a backup and showing
  /// how old it is. One damaged past reading is read from its spare copy
  /// (v6), which takes reading the file through.
  static Future<BackupHeader> readHeader(File file) async {
    final reader = await _FrameReader.open(file);
    try {
      return BackupHeader.parse(await _headerIn(reader));
    } finally {
      await reader.close();
    }
  }

  /// The spare copy of [file]'s header (v6) where the first one says
  /// something else: one of the two is damaged, and which cannot be told
  /// without a key. For a secret the first one's keyring refuses, before
  /// it is taken as wrong. Null when they are the same, or there is none.
  static Future<BackupHeader?> spareHeader(File file) async {
    final reader = await _FrameReader.open(file);
    try {
      final first = await reader.next(most: mostHeader);
      final spare = await _spareIn(reader);
      if (first == null || spare == null || _FrameReader._same(first, spare)) {
        return null;
      }
      return BackupHeader.parse(spare);
    } on BackupException {
      return null;
    } finally {
      await reader.close();
    }
  }

  /// The text of the header [reader] is at: its first frame, or, where
  /// that cannot be read as one, the spare copy.
  static Future<List<int>> _headerIn(_FrameReader reader) async {
    final first = await reader.next(most: mostHeader);
    if (first == null) {
      throw const BackupException(BackupProblem.invalidFormat, 'empty');
    }
    try {
      BackupHeader.parse(first);
      return first;
    } on BackupException {
      final spare = await _spareIn(reader);
      if (spare == null) rethrow;
      return spare;
    }
  }

  /// The spare copy of the header among the frames left in [reader], past
  /// the first [after] of them; null when there is none, or the frames
  /// cannot be told apart any more.
  static Future<List<int>?> _spareIn(
    _FrameReader reader, {
    int after = 0,
  }) async {
    try {
      var frame = await reader.nextChunk();
      for (var at = 0; frame != null; at++) {
        if (at >= after && BackupHeader.looksLike(frame)) return frame;
        frame = await reader.nextChunk();
      }
    } on BackupException {
      // A frame's length is damaged: nothing after it can be found.
    }
    return null;
  }

  static Future<List<int>> _digestOf(List<int> headerBytes) async =>
      (await Sha256().hash(headerBytes)).bytes;

  /// The backup key [header] names, of [keys]: its own keyring's, or a
  /// [BackupException].
  static Uint8List _keyOf(BackupHeader header, UnlockedKeyring keys) {
    if (header.keyring.id != keys.keyring.id) {
      throw const BackupException(BackupProblem.authenticationFailed);
    }
    try {
      return Uint8List.fromList(keys.backupKey(header.backupEpoch));
    } on RangeError {
      throw const BackupException(BackupProblem.authenticationFailed);
    }
  }

  /// The longest a backup's header can be, 1 MiB: past the longest a
  /// valid one is. Its keyring, [Keyring.encode]'s text, is at most 256 Ki
  /// characters (`Keyring.parse` refuses a longer one), all ASCII, and
  /// quoted into the header each becomes at most 2 bytes (`\"`); the
  /// header's other fields are a few hundred. Android's background job
  /// reads headers up to this too (`BackupPlan.MOST_HEADER`, held to it
  /// by kotlin_mirrors_test), so neither side leaves a valid backup
  /// unread.
  static const mostHeader = 1024 * 1024;

  /// How many leading bytes of a backup always hold its header: the
  /// 8-byte magic, the 4-byte length and the header itself, at most
  /// [mostHeader]. Enough for [headerOf] when only the start of a file
  /// can be read, such as one in a folder on the phone.
  static const headerReach = headerStart + mostHeader;

  /// The first bytes of a backup that say how far its header goes: the
  /// 8-byte magic and the 4-byte length ([headerExtent]).
  static const headerStart = 8 + 4;

  /// How many leading bytes of a backup hold its header, read from
  /// [first], its first [headerStart] bytes (or more): the magic, the
  /// length and the header, at most [headerReach]. A header is then read
  /// in two steps, these bytes and exactly that many, rather than the
  /// whole reach; Android's job reads them so too
  /// (`BackupWorker.markOf`). Throws [BackupException] when [first] is
  /// not a backup's start or names a header longer than [mostHeader].
  static int headerExtent(List<int> first) {
    final start = _magic.length;
    if (first.length < headerStart ||
        !_FrameReader._same(first.sublist(0, start), _magic)) {
      throw const BackupException(BackupProblem.invalidFormat, 'magic');
    }
    final length = ByteData.sublistView(
      Uint8List.fromList(first.sublist(start, headerStart)),
    ).getUint32(0);
    if (length > mostHeader) {
      throw const BackupException(BackupProblem.invalidFormat, 'header');
    }
    return headerStart + length;
  }

  /// Reads the header from [leading], the first bytes of a backup (at
  /// most [headerReach] are needed, [headerExtent] of them), without any
  /// key. Throws
  /// [BackupException] when they are not a backup's start or stop before
  /// the header ends.
  static BackupHeader headerOf(List<int> leading) {
    final end = headerExtent(leading);
    if (leading.length < end) {
      throw const BackupException(BackupProblem.invalidFormat, 'truncated');
    }
    return BackupHeader.parse(leading.sublist(headerStart, end));
  }

  /// Restores [file] into the empty store [into]. [keys] must be the
  /// backup's own keyring, unlocked; see [readHeader].
  ///
  /// [accept] sees every record first and throws for one the app cannot
  /// read, which fails the restore as [BackupProblem.invalidContent].
  /// When this throws, [into] may hold part of the backup; discard that
  /// store file instead of using it.
  ///
  /// Each file the backup carries is handed to [onFile] by name; without
  /// one they are skipped. One gone before the backup was delivered (an
  /// empty frame) is passed over.
  ///
  /// What was lost: nothing of the records, any damage to which fails the
  /// restore, unless [salvage] is asked for. Then every record that can
  /// still be read is restored, and those that cannot are counted: each
  /// chunk is sealed on its own, so one damaged costs its own records and
  /// no other, but a frame whose length is damaged costs all after it. A
  /// backup none of whose records can be read still fails. A file (of
  /// version 6) damaged or cut off is only ever counted: it never keeps
  /// the book from being restored.
  ///
  /// The whole pipeline of each chunk runs on a worker isolate through
  /// [into]'s connection ([EncryptedDatabase.writingApart]): the chunk is
  /// opened (AES-GCM), unzipped and decoded there, [accept] sees its
  /// records there, and they are written there, in one transaction a
  /// chunk. Only the frame read from the file comes from this isolate,
  /// and only a chunk's count of records, a file's piece or the totals
  /// come back, so a large backup restores without holding the screen
  /// still, one chunk alive at a time.
  /// [accept] is sent to that worker, so it must be sendable: a static
  /// function, or a closure over plain values (what it holds is copied to
  /// each chunk's worker). One that is not (a closure over a port, say)
  /// fails the restore as [BackupProblem.invalidContent] before anything
  /// is read.
  static Future<BackupLoss> restore({
    required File file,
    required UnlockedKeyring keys,
    required EncryptedDatabase into,
    void Function(String shelf, String id, String body)? accept,
    Future<void> Function(String name, List<int> bytes)? onFile,
    bool salvage = false,
  }) async {
    if (into.count != 0) {
      throw const BackupException(BackupProblem.targetNotEmpty);
    }
    if (accept != null) _requireSendable(accept);
    final headerBytes = await _headerSealing(file, keys, salvage: salvage);
    final header = BackupHeader.parse(headerBytes);
    // Taken from a store of a later layout than this build keeps: what
    // it held beyond the records could be lost here.
    if ((header.layout ?? 0) > EncryptedDatabase.schema) {
      throw const BackupException(BackupProblem.unsupportedVersion);
    }
    final keyBytes = _keyOf(header, keys);
    final digest = await _digestOf(headerBytes);
    final reading = _Reading(
      box: await FileBox.derive(keys, FileBox.receipts),
      onFile: onFile,
      salvage: salvage,
    );
    final reader = await _FrameReader.open(file);
    try {
      await reader.next();
      for (
        var frame = await reading.nextOf(reader);
        frame != null;
        frame = await reading.nextOf(reader)
      ) {
        if (reading.apart) {
          await reading.fileApart(frame);
          continue;
        }
        final restoring = _restoring(
          frame,
          keyBytes,
          _aad(digest, reading.tally.chunks + 1),
          accept,
          salvage: salvage,
        );
        await reading.chunk(() => into.writingApart(restoring));
      }
    } finally {
      await reader.close();
    }
    final loss = reading.settle(header);
    // The book's version goes with its records (version 5 on), so the
    // book restored opens as it was kept: not brought up again, and no
    // copy is kept before an upgrade that does nothing. A backup
    // without it leaves none, and the app brings the book up.
    if (header.book case final book?) {
      into.write(
        (w) => w.setMeta(EncryptedDatabase.bookVersionKey, book),
        counts: false,
      );
    }
    // The store stands at the revision the backup was taken at, not at
    // the count of the chunks written here.
    into.write((w) => w.continueRevision(header.revision), counts: false);
    return loss;
  }

  /// The header [file]'s chunks are sealed under, as text: the one
  /// [readHeader] reads. To [salvage], also the spare copy where the
  /// chunks open under that one instead: a first header damaged where it
  /// still reads as one. Never without: the restore screen showed what
  /// the first one says.
  static Future<List<int>> _headerSealing(
    File file,
    UnlockedKeyring keys, {
    required bool salvage,
  }) async {
    final reader = await _FrameReader.open(file);
    try {
      final read = await _headerIn(reader);
      if (!salvage || await _anyOpens(reader, read, keys)) return read;
      await reader.rewind();
      final spare = await _spareIn(reader, after: 1);
      if (spare == null || !await _anyOpens(reader, spare, keys)) return read;
      return spare;
    } finally {
      await reader.close();
    }
  }

  /// Whether any chunk of [reader]'s file opens under the header [bytes].
  static Future<bool> _anyOpens(
    _FrameReader reader,
    List<int> bytes,
    UnlockedKeyring keys,
  ) async {
    try {
      final key = SecretKey(_keyOf(BackupHeader.parse(bytes), keys));
      final digest = await _digestOf(bytes);
      await reader.rewind();
      await reader.next();
      for (var index = 1; ; index++) {
        final frame = await reader.nextChunk();
        if (frame == null || BackupHeader.looksLike(frame)) return false;
        try {
          await _open(frame, key, _aad(digest, index));
          return true;
        } on BackupException {
          // Damaged, or sealed under the other header: the next one tells.
        }
      }
    } on BackupException {
      return false;
    }
  }

  /// Throws a [BackupException] for an [accept] that cannot go in an
  /// isolate message: sent once to a port of this isolate, as each
  /// chunk's worker would be sent it, rather than fail at the first chunk
  /// with an [ArgumentError] the app would tell as an unknown fault.
  static void _requireSendable(Object accept) {
    final port = RawReceivePort();
    try {
      port.sendPort.send(accept);
    } on ArgumentError {
      // Exception to error data: what it holds is never told.
      throw const BackupException(BackupProblem.invalidContent, 'accept');
    } finally {
      port.close();
    }
  }

  /// What the worker does with one frame of a restore ([restore]): opens
  /// it, unzips and decodes its chunk, has [accept] see each record and
  /// writes them, in one transaction; what the caller needs of it comes
  /// back ([_Opened]). Built from plain values only (the frame, the
  /// backup key of its epoch as bytes, the AAD and [accept]), so the
  /// closure sent to the worker carries no store and never the keyring:
  /// only that one key, as [writeAll]'s worker is sent it, copied to the
  /// worker and let go of there unwiped.
  static Future<_Opened> Function(ApartStore store) _restoring(
    List<int> frame,
    Uint8List keyBytes,
    List<int> aad,
    void Function(String shelf, String id, String body)? accept, {
    required bool salvage,
  }) => (store) async {
    final chunk = await _open(frame, SecretKey(keyBytes), aad);
    switch (chunk['type']) {
      case 'rows':
        final taken = <RowChange>[];
        for (final (shelf, id, body) in _items(chunk)) {
          try {
            accept?.call(shelf, id, body);
          } on Object {
            // Left out, and counted as lost by the caller.
            if (salvage) continue;
            // Exception to error data: a shelf is the name of a table.
            throw BackupException(BackupProblem.invalidContent, shelf);
          }
          taken.add(RowChange.put(shelf, id, body));
        }
        if (taken.isNotEmpty) store.write(taken);
        return _RowsOpened(taken.length);
      case 'file':
        return _PieceOpened.of(chunk);
      case 'end':
        return _EndOpened.of(chunk);
      default:
        throw const BackupException(BackupProblem.invalidFormat, 'chunk');
    }
  };

  /// The shortest a sealed chunk can be: a nonce, no text and the tag.
  static const _shortestChunk = 12 + 16;

  static List<int> _aad(List<int> digest, int index) => [
    ...ascii.encode('ETV2BK/3/'),
    ...digest,
    ...(ByteData(4)..setUint32(0, index)).buffer.asUint8List(),
  ];

  static void _frame(IOSink sink, List<int> bytes) {
    // Refused here rather than written: the reader would refuse it.
    if (bytes.length > maxFrame) {
      throw const BackupException(BackupProblem.invalidContent, 'too large');
    }
    sink.add(_length(bytes.length));
    sink.add(bytes);
  }

  /// [length] as it stands before a frame.
  static List<int> _length(int length) =>
      (ByteData(4)..setUint32(0, length)).buffer.asUint8List();

  static Future<Map<String, Object?>> _open(
    List<int> frame,
    SecretKey key,
    List<int> aad,
  ) async {
    if (frame.length < _shortestChunk) {
      throw const BackupException(BackupProblem.invalidFormat, 'frame');
    }
    final List<int> plain;
    try {
      plain = await _cipher.decrypt(
        SecretBox(
          frame.sublist(12, frame.length - 16),
          nonce: frame.sublist(0, 12),
          mac: Mac(frame.sublist(frame.length - 16)),
        ),
        secretKey: key,
        aad: aad,
      );
    } on SecretBoxAuthenticationError {
      throw const BackupException(BackupProblem.authenticationFailed);
    }
    try {
      return jsonDecode(utf8.decode(gzip.decode(plain)))
          as Map<String, Object?>;
    } on Object {
      throw const BackupException(BackupProblem.invalidFormat, 'chunk');
    }
  }

  static List<(String, String, String)> _items(Map<String, Object?> chunk) {
    final items = chunk['items'];
    if (items is! List) {
      throw const BackupException(BackupProblem.invalidFormat, 'items');
    }
    return [
      for (final item in items)
        if (item case [final String shelf, final String id, final String body])
          (shelf, id, body)
        else
          throw const BackupException(BackupProblem.invalidFormat, 'item'),
    ];
  }
}

/// What a restore's worker hands back of one chunk ([LedgerBackup.restore]):
/// never its records, which stay on the worker and go into the store there.
sealed class _Opened {
  const _Opened();
}

/// A chunk of records, [count] of them, checked and written.
final class _RowsOpened extends _Opened {
  const _RowsOpened(this.count);

  final int count;
}

/// A piece of the file [name], as versions 3 to 5 sealed one: its [bytes],
/// and whether [more] follow.
final class _PieceOpened extends _Opened {
  const _PieceOpened(this.name, this.bytes, this.more);

  factory _PieceOpened.of(Map<String, Object?> chunk) {
    final name = chunk['name'];
    final data = chunk['data'];
    final more = chunk['more'] ?? false;
    if (name is! String || data is! String || more is! bool) {
      throw const BackupException(BackupProblem.invalidFormat, 'file');
    }
    try {
      return _PieceOpened(name, base64Decode(data), more);
    } on FormatException {
      throw const BackupException(BackupProblem.invalidFormat, 'file');
    }
  }

  final String name;
  final Uint8List bytes;
  final bool more;
}

/// A file named by the last chunk of a version 6 backup, and its length.
typedef _Named = ({String name, int length});

/// The last chunk: the totals it states.
final class _EndOpened extends _Opened {
  const _EndOpened({
    required this.chunks,
    required this.rows,
    required this.files,
    this.named,
  });

  factory _EndOpened.of(Map<String, Object?> chunk) {
    final chunks = chunk['chunks'];
    final rows = chunk['rows'];
    if (chunks is! int || rows is! int) {
      throw const BackupException(BackupProblem.invalidFormat, 'end');
    }
    switch (chunk['files']) {
      case null:
        return _EndOpened(chunks: chunks, rows: rows, files: 0);
      case final int files:
        return _EndOpened(chunks: chunks, rows: rows, files: files);
      case final List<Object?> files:
        final named = <_Named>[
          for (final file in files)
            if (file case [final String name, final int length])
              (name: name, length: length)
            else
              throw const BackupException(BackupProblem.invalidFormat, 'end'),
        ];
        return _EndOpened(
          chunks: chunks,
          rows: rows,
          files: named.length,
          named: named,
        );
      default:
        throw const BackupException(BackupProblem.invalidFormat, 'end');
    }
  }

  final int chunks;
  final int rows;

  /// How many files there are.
  final int files;

  /// The files that follow the chunks (version 6); null when they were
  /// sealed in chunks before this one.
  final List<_Named>? named;
}

/// What the frames read so far come to, held against the totals the last
/// chunk states and the header's.
final class _Tally {
  /// The chunks met, the last included.
  var chunks = 0;
  var rows = 0;
  var files = 0;

  /// The last chunk, once met.
  _EndOpened? end;

  /// The frames after the last chunk.
  var _after = 0;

  /// Counts [chunk], opened, of a backup being checked.
  void chunk(Map<String, Object?> chunk) {
    if (end != null) {
      throw const BackupException(BackupProblem.invalidFormat, 'tail');
    }
    chunks++;
    switch (chunk['type']) {
      case 'rows':
        rows += LedgerBackup._items(chunk).length;
      case 'end':
        end = _EndOpened.of(chunk);
      default:
        throw const BackupException(BackupProblem.invalidFormat, 'chunk');
    }
  }

  /// The file [frame] is, after the last chunk, counted; null for one not
  /// of the length stated, and for the first of them, the spare copy of
  /// the header.
  _Named? apart(List<int> frame) {
    if (_after++ == 0) return null;
    final named = end!.named!;
    if (_after - 2 >= named.length) {
      throw const BackupException(BackupProblem.invalidFormat, 'tail');
    }
    final file = named[_after - 2];
    // An empty frame: a file gone before the backup was delivered.
    if (frame.isNotEmpty && frame.length != file.length) return null;
    files++;
    return file;
  }

  /// Throws unless every record stated was met, and every file sealed in
  /// a chunk; those after the chunks (version 6) are [checkApart]'s.
  void check(BackupHeader header) {
    final end = this.end;
    if (end == null || rows != header.rows) {
      throw const BackupException(BackupProblem.invalidFormat, 'truncated');
    }
    if (end.chunks != chunks - 1 || end.rows != rows) {
      throw const BackupException(BackupProblem.invalidFormat, 'end');
    }
    if (end.named == null && end.files != files) {
      throw const BackupException(BackupProblem.invalidFormat, 'end');
    }
  }

  /// Throws unless the spare header and every file after it are there.
  void checkApart() {
    if (_after == 0 || end?.files != files) {
      throw const BackupException(BackupProblem.invalidFormat, 'files');
    }
  }
}

/// What a restore could not read of a backup ([LedgerBackup.restore]).
final class BackupLoss {
  const BackupLoss({required this.rows, required this.files});

  /// How many of the backup's records are missing.
  final int rows;

  /// How many of its files are missing; null when the part that counts
  /// them is damaged itself.
  final int? files;

  bool get isNone => rows == 0 && files == 0;

  @override
  // Exception to error data: counts.
  String toString() => 'BackupLoss($rows rows, $files files)';
}

/// A backup being restored: what was read of it, and the files it carries
/// handed on. Damage to a chunk is thrown on, or passed over to
/// [salvage] the rest.
final class _Reading {
  _Reading({required this._box, required this._onFile, required this.salvage});

  final FileBox _box;
  final Future<void> Function(String name, List<int> bytes)? _onFile;
  final bool salvage;

  final tally = _Tally();

  /// Whether the frames left are the plain ones after the last chunk.
  bool get apart => tally.end?.named != null;

  /// The last chunk was damaged, so the files after it have no names.
  var _nameless = false;

  /// Files damaged, each counted once.
  var _damaged = 0;

  /// The file whose pieces are being read (up to version 5), until its
  /// last piece.
  String? _piecesOf;
  final _pieces = BytesBuilder(copy: false);

  /// The next frame of [reader]; null at the end, or where nothing after
  /// can be told apart.
  Future<List<int>?> nextOf(_FrameReader reader) async {
    try {
      if (!salvage || apart) return await reader.next();
      final frame = await reader.nextChunk();
      if (frame != null && BackupHeader.looksLike(frame)) {
        // The spare copy of the header, where a chunk was expected: the
        // last chunk, before it, was damaged.
        _nameless = true;
        return null;
      }
      return frame;
    } on BackupException {
      if (!salvage && !apart) rethrow;
      return null;
    }
  }

  /// Counts the chunk [open] opens, and keeps a file's piece.
  Future<void> chunk(Future<_Opened> Function() open) async {
    if (tally.end != null) {
      if (salvage) return;
      throw const BackupException(BackupProblem.invalidFormat, 'tail');
    }
    tally.chunks++;
    final _Opened opened;
    try {
      opened = await open();
    } on BackupException {
      if (!salvage) rethrow;
      _pieces.clear();
      _piecesOf = null;
      return;
    }
    switch (opened) {
      case _RowsOpened(:final count):
        tally.rows += count;
      case final _PieceOpened piece:
        await _piece(piece);
      case final _EndOpened end:
        if (_piecesOf != null && !salvage) {
          throw const BackupException(BackupProblem.invalidFormat, 'end');
        }
        tally.end = end;
    }
  }

  Future<void> _piece(_PieceOpened piece) async {
    final _PieceOpened(:name, :bytes, :more) = piece;
    if (_piecesOf != name) {
      if (_piecesOf != null && !salvage) {
        throw const BackupException(BackupProblem.invalidFormat, 'file');
      }
      _pieces.clear();
      // Its first piece was damaged: the rest of it is no file.
      if (salvage && !FileBox.sealed(bytes)) return;
    }
    _pieces.add(bytes);
    _piecesOf = more ? name : null;
    if (more) return;
    tally.files++;
    await _onFile?.call(name, _pieces.takeBytes());
  }

  /// Hands on the file [frame] is, after the last chunk.
  Future<void> fileApart(List<int> frame) async {
    final _Named? file;
    try {
      file = tally.apart(frame);
    } on BackupException {
      if (!salvage) rethrow;
      return;
    }
    if (file == null || frame.isEmpty) return;
    if (!await _box.opens(file.name, frame)) {
      _damaged++;
      return;
    }
    await _onFile?.call(file.name, frame);
  }

  /// What was lost, everything read; throws when that is any record,
  /// unless it is to [salvage] the rest and there is a rest.
  BackupLoss settle(BackupHeader header) {
    if (!salvage) {
      tally.check(header);
    } else if (tally.rows == 0 && header.rows > 0) {
      throw const BackupException(BackupProblem.authenticationFailed);
    }
    final told = tally.end?.files;
    return BackupLoss(
      rows: header.rows - tally.rows,
      files: _nameless || told == null ? null : told - tally.files + _damaged,
    );
  }
}

/// One file a backup is written to ([LedgerBackup.writeAll]): its
/// [backupId] (the book's lineage is added to it) and the [files] it
/// carries beside the records, by name.
final class BackupTarget {
  const BackupTarget({
    required this.file,
    required this.backupId,
    this.files = const {},
    this.filesLater = false,
  });

  final File file;
  final String backupId;

  /// Files sealed already with the keyring's own [FileBox], such as the
  /// receipt photos.
  final Map<String, File> files;

  /// Whether [files] are only named in the backup, for who delivers it to
  /// add them at its end: each after its length in 4 bytes, big-endian,
  /// in the order of [files].
  final bool filesLater;
}

/// A [BackupTarget] as the worker is handed it: plain values only.
typedef _Target = ({
  String path,
  String backupId,
  Map<String, String> files,
  bool filesLater,
});

/// How large the chunks of a backup are: records, and their text.
typedef _Sizes = ({int count, int text});

/// One file of a backup being written, on the worker: its header's frame
/// first, then each chunk sealed under the header's digest and its place.
final class _Sealer {
  _Sealer._(this._target, this._sink, this._header, this._digest, this._key);

  final _Target _target;
  final IOSink _sink;
  final List<int> _header;
  final List<int> _digest;
  final SecretKey _key;
  var _index = 0;
  var _closed = false;

  static Future<_Sealer> open(
    _Target target,
    BackupHeader header,
    SecretKey key,
  ) async {
    final headerBytes = utf8.encode(jsonEncode(header.toJson()));
    final digest = await LedgerBackup._digestOf(headerBytes);
    final sink = File(target.path).openWrite();
    sink.add(LedgerBackup._magic);
    LedgerBackup._frame(sink, headerBytes);
    return _Sealer._(target, sink, headerBytes, digest, key);
  }

  /// Seals [plain], a chunk compressed, as the next frame.
  Future<void> seal(List<int> plain) async {
    _index++;
    final box = await LedgerBackup._cipher.encrypt(
      plain,
      secretKey: _key,
      aad: LedgerBackup._aad(_digest, _index),
    );
    // One typed buffer: a frame of boxed ints would be eight times its
    // size, and garbage the screen's isolate pays for too.
    final nonce = box.nonce.length;
    final sealed = box.cipherText.length;
    LedgerBackup._frame(
      _sink,
      Uint8List(nonce + sealed + box.mac.bytes.length)
        ..setAll(0, box.nonce)
        ..setAll(nonce, box.cipherText)
        ..setAll(nonce + sealed, box.mac.bytes),
    );
  }

  /// The last chunk: the totals, so a file cut short is told, and each
  /// file with its length; then the spare copy of the header, and the
  /// files themselves unless they are added later.
  Future<void> end(int rows) async {
    final files = [
      for (final MapEntry(key: name, value: path) in _target.files.entries)
        (name: name, file: File(path), length: File(path).lengthSync()),
    ];
    await seal(
      LedgerBackup._compressed({
        'type': 'end',
        'chunks': _index,
        'rows': rows,
        'files': [
          for (final f in files) [f.name, f.length],
        ],
      }),
    );
    LedgerBackup._frame(_sink, _header);
    if (!_target.filesLater) {
      for (final f in files) {
        if (f.length > LedgerBackup.maxFrame) {
          throw const BackupException(
            BackupProblem.invalidContent,
            'too large',
          );
        }
        _sink.add(LedgerBackup._length(f.length));
        await _sink.addStream(f.file.openRead(0, f.length));
      }
    }
    await _sink.flush();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _sink.close();
  }

  /// Refuses a file past [LedgerBackup.maxBackupBytes], else waits until
  /// it is on the disk ([LedgerBackup.settle]).
  Future<void> settled() async {
    final written = File(_target.path);
    if (await written.length() > LedgerBackup.maxBackupBytes) {
      await written.delete();
      throw const BackupException(BackupProblem.tooLarge);
    }
    await LedgerBackup.settle(written);
  }
}

/// Reads length-prefixed frames one at a time, so memory stays bounded by
/// the largest chunk.
final class _FrameReader {
  _FrameReader._(this._file);

  final RandomAccessFile _file;

  static Future<_FrameReader> open(File file) async {
    if (await file.length() > LedgerBackup.maxBackupBytes) {
      throw const BackupException(BackupProblem.tooLarge);
    }
    final handle = await file.open();
    final reader = _FrameReader._(handle);
    final magic = await handle.read(LedgerBackup._magic.length);
    if (!_same(magic, LedgerBackup._magic)) {
      await handle.close();
      throw const BackupException(BackupProblem.invalidFormat, 'magic');
    }
    return reader;
  }

  /// The next frame where a sealed chunk is to be: null at the end, and at
  /// one too short to be a chunk, which a damaged length or a file of zeros
  /// from there on leaves. Nothing after it can be told apart.
  Future<List<int>?> nextChunk() async {
    final frame = await next();
    if (frame == null || frame.length < LedgerBackup._shortestChunk) {
      return null;
    }
    return frame;
  }

  /// The next frame, of at most [most] bytes; null at the end.
  Future<List<int>?> next({int most = LedgerBackup.maxFrame}) async {
    final prefix = await _file.read(4);
    if (prefix.isEmpty) return null;
    if (prefix.length != 4) {
      throw const BackupException(BackupProblem.invalidFormat, 'length');
    }
    final length = ByteData.sublistView(prefix).getUint32(0);
    if (length > most) {
      throw const BackupException(BackupProblem.invalidFormat, 'size');
    }
    final bytes = await _file.read(length);
    if (bytes.length != length) {
      throw const BackupException(BackupProblem.invalidFormat, 'truncated');
    }
    return bytes;
  }

  /// Back to the first frame.
  Future<void> rewind() => _file.setPosition(LedgerBackup._magic.length);

  Future<void> close() => _file.close();

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
