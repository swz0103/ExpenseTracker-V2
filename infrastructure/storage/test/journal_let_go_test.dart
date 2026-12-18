import 'dart:io';

import 'package:storage/old_journal.dart';
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// A full phone as the file is compacted (SQLITE_FULL).
void _full() => throw SqliteException(
  extendedResultCode: 13,
  message: 'database or disk is full',
);

/// Decision D174 (ADR-0014 option B): the app keeps no journal of
/// postings, and lets go of one an earlier version kept, on a worker,
/// giving its room back; the records stay as they were.
void main() {
  late Directory directory;
  late File file;
  late StorageKey key;
  late EncryptedDatabase store;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('journal-let-go-');
    file = File('${directory.path}/ledger.db');
    key = StorageKey.random();
    store = EncryptedDatabase.open(file, key);
  });

  tearDown(() {
    store.close();
    directory.deleteSync(recursive: true);
  });

  /// The file and its log, in bytes.
  int size() {
    final log = File('${file.path}-wal');
    return file.lengthSync() + (log.existsSync() ? log.lengthSync() : 0);
  }

  /// Records, and a journal of [intents] intents beside them, its mark
  /// and a comparison kept, as a version before D174 left the file.
  void keptByEarlierVersion({int intents = 3000}) {
    store.write((w) {
      for (var i = 0; i < 200; i++) {
        w.put('entry', 'e$i', '{"id":"e$i","amount":$i}');
      }
    });
    keepOldJournal(store, intents: intents);
  }

  test('a journal an earlier version kept is let go, its room given back, '
      'the records as they were', () async {
    keptByEarlierVersion();
    final rows = [for (final r in store.rows()) (r.shelf, r.id, r.body)];
    final revision = store.revision;
    expect(store.holdsJournal, isTrue);
    final before = size();

    final done = await store.letGoJournalApart();

    expect(done, (cleared: true, compacted: true));
    expect(store.holdsJournal, isFalse);
    expect(store.meta('journal.rules'), isNull);
    expect(store.meta('journal.checked.build'), isNull);
    expect(store.meta(journalDroppedKey), isNull, reason: 'room given back');
    expect(store.revision, revision, reason: 'the records did not change');
    expect([for (final r in store.rows()) (r.shelf, r.id, r.body)], rows);
    expect(store.integrityCheck(), 'ok');
    expect(
      size(),
      lessThan(before ~/ 2),
      reason: 'the journal took most of the file ($before bytes)',
    );

    // Still the ledger's own file, under its key, the journal's tables
    // not made again.
    store.close();
    store = EncryptedDatabase.open(file, key);
    expect([for (final r in store.rows()) (r.shelf, r.id, r.body)], rows);
    expect(store.holdsJournal, isFalse);
  });

  test('run again, it finds nothing to do', () async {
    keptByEarlierVersion(intents: 10);
    await store.letGoJournalApart();
    final revision = store.revision;

    expect(store.holdsJournal, isFalse);
    expect(await store.letGoJournalApart(), (cleared: false, compacted: false));
    expect(store.revision, revision);
  });

  test('a file that holds no journal is not compacted', () async {
    store.write((w) => w.put('entry', 'e', '{}'));
    expect(store.holdsJournal, isFalse);
    expect(await store.letGoJournalApart(), (cleared: false, compacted: false));
  });

  test('a full phone as the file is compacted leaves the records as they '
      'were and the room noted, given back at the next try', () async {
    keptByEarlierVersion();
    final rows = [for (final r in store.rows()) (r.shelf, r.id, r.body)];

    await expectLater(
      store.letGoJournalApart(beforeCompacting: _full),
      throwsA(isA<SqliteException>()),
    );
    expect(
      store.meta('journal.rules'),
      isNull,
      reason: 'the journal is let go',
    );
    expect(store.meta(journalDroppedKey), 1, reason: 'its room still owed');
    expect(store.holdsJournal, isTrue, reason: 'tried again');
    expect([for (final r in store.rows()) (r.shelf, r.id, r.body)], rows);
    expect(store.integrityCheck(), 'ok');
    final before = size();

    expect(await store.letGoJournalApart(), (cleared: false, compacted: true));
    expect(store.holdsJournal, isFalse);
    expect(size(), lessThan(before));
    expect([for (final r in store.rows()) (r.shelf, r.id, r.body)], rows);
  });

  test('a store being copied is not compacted: the room stays noted', () async {
    keptByEarlierVersion(intents: 10);
    store.freeze();
    expect(await store.letGoJournalApart(), (cleared: true, compacted: false));
    expect(store.meta(journalDroppedKey), 1);
    store.thaw();
    expect(await store.letGoJournalApart(), (cleared: false, compacted: true));
    expect(store.holdsJournal, isFalse);
  });

  test('the empty tables an earlier version made at every opening are '
      'dropped, with no room to give back', () async {
    store.write((w) => w.put('entry', 'e', '{}'));
    // As the last version left a file whose journal it had let go: the
    // tables made again, empty, nothing in its meta.
    keepOldJournal(store, intents: 0, marked: false);
    final revision = store.revision;
    expect(store.holdsJournal, isTrue);

    expect(await store.letGoJournalApart(), (cleared: false, compacted: false));
    expect(store.holdsJournal, isFalse);
    expect(store.revision, revision);
    expect(store.row('entry', 'e')?.body, '{}');
  });
}
