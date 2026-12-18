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
  /// and the store's layout ([book], [layout]).
  static const current = 5;

  /// The versions this app reads: every one it has written since backups
  /// were kept for good (docs/adr/0010-data-that-lasts.md). A version is
  /// added when the format changes and never taken out; reading an older
  /// one brings it up to [current].
  static const readable = {3, 4, 5};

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

  static BackupHeader parse(List<int> bytes) {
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

/// Backup format v5: every record of the ledger, then any files kept
/// beside it, such as receipt photos.
///
/// File: an 8-byte magic, then length-prefixed frames. Frame 0 is the
/// header in plain JSON. Every later frame is one gzip-compressed JSON chunk
/// sealed with AES-256-GCM under the keyring's backup key; its AAD binds
/// the header digest and the chunk's position, so chunks cannot be swapped,
/// dropped, reordered or moved to another backup. The last chunk states
/// the totals, so a truncated file is detected.
///
/// No frame is larger than [maxFrame], on writing as on reading, so every
/// backup written can be read: records go into chunks of at most
/// [chunkBytes] of text, and a file into pieces of at most [pieceBytes],
/// each piece but the last marked `more`.
abstract final class LedgerBackup {
  static final _magic = ascii.encode('ETV2BK3\n');

  /// The largest frame a backup may hold.
  static const maxFrame = 64 * 1024 * 1024;

  /// The largest backup file, 4 GiB: one larger is refused before any of
  /// it is read, and a backup that would be larger is not written, so
  /// every backup written can be read.
  static const maxBackupBytes = 4 * 1024 * 1024 * 1024;

  /// The most bytes of a file one chunk carries: base64 makes it 4/3 as
  /// large, and gzip of the worst (random) bytes adds little, so a piece's
  /// frame stays far under [maxFrame].
  static const pieceBytes = 16 * 1024 * 1024;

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
    int pieceBytes = pieceBytes,
    int chunkBytes = chunkBytes,
  }) async => (await writeAll(
    store: store,
    keys: keys,
    targets: [BackupTarget(file: file, backupId: backupId, files: files)],
    createdAt: createdAt,
    chunkSize: chunkSize,
    pieceBytes: pieceBytes,
    chunkBytes: chunkBytes,
  )).single;

  /// Writes a backup of [store] to each of [targets] from one read of
  /// it (review 144 R144-2): the records are read, made into chunks and
  /// compressed once; each file is sealed under a header of its own
  /// (its own id, the chunks bound to it), and carries its own photos.
  /// The headers, in the order of [targets].
  ///
  /// The records are read a page at a time, each page made into chunks,
  /// compressed, sealed and written before the next is read, so only a
  /// page of them is alive at once (review 144 R144-3, PRF-05), all of
  /// it on a worker isolate ([EncryptedDatabase.readPaged]): the screen
  /// keeps moving and the records never come back to the caller's
  /// isolate (D41). The store is never held: a save goes in at once,
  /// and the backup is still one state of the book, the one the read
  /// began at (a record changed meanwhile is read as it was; review 149
  /// R149-1). Only a large change made meanwhile has it written again
  /// from the start. The format is the one this version always wrote:
  /// the header first, its count of records the book's as the read
  /// began, and a reader of any version since 5 reads it as before.
  static Future<List<BackupHeader>> writeAll({
    required EncryptedDatabase store,
    required UnlockedKeyring keys,
    required List<BackupTarget> targets,
    required DateTime createdAt,
    int chunkSize = 1000,
    int pieceBytes = pieceBytes,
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
            ),
        ],
        createdAt: createdAt,
        keyring: keys.keyring.exported,
        epoch: epoch,
        keyBytes: List<int>.of(keys.backupKey(epoch)),
        sizes: (count: chunkSize, piece: pieceBytes, text: chunkBytes),
      ),
    );
  }

  /// What the worker does with the book read ([writeAll]): each header,
  /// then every frame of each file. Built from plain values only (no
  /// store, never the keyring: the backup key of [epoch] as bytes), so
  /// the closure sent to the worker carries nothing else. Run again from the start should the book change while
  /// it is read: each file is written anew.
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
        await sealer.sealFiles(sizes.piece);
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
  /// system (PRF-07): a backup is renamed into place right after it is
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

  /// Reads [file] through to its end and opens its last chunk with
  /// [keys] (PRF-07): the backup just written is whole, every frame there
  /// and the totals its end states those of the frames, before an older
  /// one is let go for it. Its header; throws [BackupException] when it is
  /// not a whole backup sealed with [keys].
  static Future<BackupHeader> verify(File file, UnlockedKeyring keys) async {
    final reader = await _FrameReader.open(file);
    try {
      final headerBytes = await reader.next();
      if (headerBytes == null) {
        throw const BackupException(BackupProblem.invalidFormat, 'empty');
      }
      final header = BackupHeader.parse(headerBytes);
      var index = 0;
      List<int>? last;
      for (
        var frame = await reader.next();
        frame != null;
        frame = await reader.next()
      ) {
        index++;
        last = frame;
      }
      if (last == null) {
        throw const BackupException(BackupProblem.invalidFormat, 'truncated');
      }
      final digest = (await Sha256().hash(headerBytes)).bytes;
      final end = await _open(
        last,
        SecretKey(keys.backupKey(header.backupEpoch)),
        _aad(digest, index),
      );
      if (end['type'] != 'end' || end['chunks'] != index - 1) {
        throw const BackupException(BackupProblem.invalidFormat, 'truncated');
      }
      return header;
    } finally {
      await reader.close();
    }
  }

  /// Reads the header without any key, for choosing a backup and showing
  /// how old it is.
  static Future<BackupHeader> readHeader(File file) async {
    final reader = await _FrameReader.open(file);
    try {
      final first = await reader.next();
      if (first == null) {
        throw const BackupException(BackupProblem.invalidFormat, 'empty');
      }
      return BackupHeader.parse(first);
    } finally {
      await reader.close();
    }
  }

  /// The longest a backup's header can be, 1 MiB: past the longest a
  /// valid one is. Its keyring, [Keyring.encode]'s text, is at most 256 Ki
  /// characters (`Keyring.parse` refuses a longer one), all ASCII, and
  /// quoted into the header each becomes at most 2 bytes (`\"`); the
  /// header's other fields are a few hundred. Android's background job
  /// reads headers up to this too (`BackupPlan.MOST_HEADER`, held to it
  /// by kotlin_mirrors_test), so neither side leaves a valid backup
  /// unread (review 138 R138-2).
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
  /// whole reach (review 145 R145-1); Android's job reads them so too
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
  /// one they are skipped.
  ///
  /// The whole pipeline of each chunk runs on a worker isolate through
  /// [into]'s connection ([EncryptedDatabase.writingApart]): the chunk is
  /// opened (AES-GCM), unzipped and decoded there, [accept] sees its
  /// records there, and they are written there, in one transaction a
  /// chunk. Only the frame read from the file comes from this isolate,
  /// and only a chunk's count of records, a file's piece or the totals
  /// come back, so a large backup restores without holding the screen
  /// still (DAT-03, review 155 R155-1), one chunk alive at a time.
  /// [accept] is sent to that worker, so it must be sendable: a static
  /// function, or a closure over plain values (what it holds is copied to
  /// each chunk's worker). One that is not (a closure over a port, say)
  /// fails the restore as [BackupProblem.invalidContent] before anything
  /// is read (review 157 R157-2).
  static Future<BackupHeader> restore({
    required File file,
    required UnlockedKeyring keys,
    required EncryptedDatabase into,
    void Function(String shelf, String id, String body)? accept,
    Future<void> Function(String name, List<int> bytes)? onFile,
  }) async {
    if (into.count != 0) {
      throw const BackupException(BackupProblem.targetNotEmpty);
    }
    if (accept != null) _requireSendable(accept);
    final reader = await _FrameReader.open(file);
    try {
      final headerBytes = await reader.next();
      if (headerBytes == null) {
        throw const BackupException(BackupProblem.invalidFormat, 'empty');
      }
      final header = BackupHeader.parse(headerBytes);
      // Taken from a store of a later layout than this build keeps: what
      // it held beyond the records could be lost here.
      if ((header.layout ?? 0) > EncryptedDatabase.schema) {
        throw const BackupException(BackupProblem.unsupportedVersion);
      }
      if (header.keyring.id != keys.keyring.id) {
        throw const BackupException(BackupProblem.authenticationFailed);
      }
      final Uint8List backupKey;
      try {
        backupKey = keys.backupKey(header.backupEpoch);
      } on RangeError {
        throw const BackupException(BackupProblem.authenticationFailed);
      }
      final keyBytes = Uint8List.fromList(backupKey);
      final digest = (await Sha256().hash(headerBytes)).bytes;
      var index = 0;
      var rows = 0;
      var files = 0;
      var ended = false;
      // The file whose pieces are being read, until its last piece.
      String? piecesOf;
      final pieces = BytesBuilder(copy: false);
      while (true) {
        final frame = await reader.next();
        if (frame == null) break;
        if (ended) {
          throw const BackupException(BackupProblem.invalidFormat, 'tail');
        }
        index++;
        final opened = await into.writingApart(
          _restoring(frame, keyBytes, _aad(digest, index), accept),
        );
        switch (opened) {
          case _RowsOpened(:final count):
            rows += count;
          case _PieceOpened(:final name, :final bytes, :final more):
            if (piecesOf != null && piecesOf != name) {
              throw const BackupException(BackupProblem.invalidFormat, 'file');
            }
            pieces.add(bytes);
            if (more) {
              piecesOf = name;
              break;
            }
            piecesOf = null;
            files++;
            await onFile?.call(name, pieces.takeBytes());
          case _EndOpened(:final chunks, rows: final total, files: final told):
            if (piecesOf != null ||
                chunks != index - 1 ||
                total != rows ||
                (told ?? 0) != files) {
              throw const BackupException(BackupProblem.invalidFormat, 'end');
            }
            ended = true;
        }
      }
      if (!ended || rows != header.rows) {
        throw const BackupException(BackupProblem.invalidFormat, 'truncated');
      }
      // The book's version goes with its records (version 5 on), so the
      // book restored opens as it was kept: not brought up again, and no
      // copy is kept before an upgrade that does nothing (D26). A backup
      // without it leaves none, and the app brings the book up.
      if (header.book case final book?) {
        into.write(
          (w) => w.setMeta(EncryptedDatabase.bookVersionKey, book),
          counts: false,
        );
      }
      // The store stands at the revision the backup was taken at, not at
      // the count of the chunks written here (review 27, D115).
      into.write((w) => w.continueRevision(header.revision), counts: false);
      return header;
    } finally {
      await reader.close();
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
  /// worker and let go of there unwiped (review 157 R157-2).
  static Future<_Opened> Function(ApartStore store) _restoring(
    List<int> frame,
    Uint8List keyBytes,
    List<int> aad,
    void Function(String shelf, String id, String body)? accept,
  ) => (store) async {
    final chunk = await _open(frame, SecretKey(keyBytes), aad);
    switch (chunk['type']) {
      case 'rows':
        final items = _items(chunk);
        for (final (shelf, id, body) in items) {
          try {
            accept?.call(shelf, id, body);
          } on Object {
            // Exception to error data: a shelf is the name of a table.
            throw BackupException(BackupProblem.invalidContent, shelf);
          }
        }
        store.write([
          for (final (shelf, id, body) in items) RowChange.put(shelf, id, body),
        ]);
        return _RowsOpened(items.length);
      case 'file':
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
      case 'end':
        return _EndOpened(
          chunks: chunk['chunks'],
          rows: chunk['rows'],
          files: chunk['files'],
        );
      default:
        throw const BackupException(BackupProblem.invalidFormat, 'chunk');
    }
  };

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
    sink.add((ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List());
    sink.add(bytes);
  }

  static Future<Map<String, Object?>> _open(
    List<int> frame,
    SecretKey key,
    List<int> aad,
  ) async {
    if (frame.length < 28) {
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

/// A piece of the file [name]: its [bytes], and whether [more] follow.
final class _PieceOpened extends _Opened {
  const _PieceOpened(this.name, this.bytes, this.more);

  final String name;
  final Uint8List bytes;
  final bool more;
}

/// The last chunk: the totals it states, as read, weighed by the caller.
final class _EndOpened extends _Opened {
  const _EndOpened({
    required this.chunks,
    required this.rows,
    required this.files,
  });

  final Object? chunks;
  final Object? rows;
  final Object? files;
}

/// One file a backup is written to ([LedgerBackup.writeAll]): its
/// [backupId] (the book's lineage is added to it) and the [files] it
/// carries beside the records, by name.
final class BackupTarget {
  const BackupTarget({
    required this.file,
    required this.backupId,
    this.files = const {},
  });

  final File file;
  final String backupId;
  final Map<String, File> files;
}

/// A [BackupTarget] as the worker is handed it: plain values only.
typedef _Target = ({String path, String backupId, Map<String, String> files});

/// How large the chunks of a backup are: records, a file's piece, text.
typedef _Sizes = ({int count, int piece, int text});

/// One file of a backup being written, on the worker: its header's frame
/// first, then each chunk sealed under the header's digest and its place.
final class _Sealer {
  _Sealer._(this._target, this._sink, this._digest, this._key);

  final _Target _target;
  final IOSink _sink;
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
    final digest = (await Sha256().hash(headerBytes)).bytes;
    final sink = File(target.path).openWrite();
    sink.add(LedgerBackup._magic);
    LedgerBackup._frame(sink, headerBytes);
    return _Sealer._(target, sink, digest, key);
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

  /// Each file this one carries, in pieces of at most [piece] bytes, read
  /// one piece at a time.
  Future<void> sealFiles(int piece) async {
    for (final MapEntry(key: name, value: source) in _target.files.entries) {
      final handle = await File(source).open();
      try {
        final length = await handle.length();
        var at = 0;
        do {
          final bytes = await handle.read(piece);
          at += bytes.length;
          await seal(
            LedgerBackup._compressed({
              'type': 'file',
              'name': name,
              'data': base64Encode(bytes),
              if (at < length) 'more': true,
            }),
          );
        } while (at < length);
      } finally {
        await handle.close();
      }
    }
  }

  /// The last chunk: the totals, so a file cut short is told.
  Future<void> end(int rows) async {
    await seal(
      LedgerBackup._compressed({
        'type': 'end',
        'chunks': _index,
        'rows': rows,
        if (_target.files.isNotEmpty) 'files': _target.files.length,
      }),
    );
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

  Future<List<int>?> next() async {
    final prefix = await _file.read(4);
    if (prefix.isEmpty) return null;
    if (prefix.length != 4) {
      throw const BackupException(BackupProblem.invalidFormat, 'length');
    }
    final length = ByteData.sublistView(prefix).getUint32(0);
    if (length > LedgerBackup.maxFrame) {
      throw const BackupException(BackupProblem.invalidFormat, 'size');
    }
    final bytes = await _file.read(length);
    if (bytes.length != length) {
      throw const BackupException(BackupProblem.invalidFormat, 'truncated');
    }
    return bytes;
  }

  Future<void> close() => _file.close();

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
