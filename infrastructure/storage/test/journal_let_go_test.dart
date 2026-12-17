import 'dart:io';

import 'package:kernel/kernel.dart';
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

  /// Records, and a journal of [intents] intents posted from them, its
  /// mark and a comparison kept, as a version before D174 left the file.
  void keptByEarlierVersion({int intents = 3000}) {
    store.write((w) {
      for (var i = 0; i < 200; i++) {
        w.put('entry', 'e$i', '{"id":"e$i","amount":$i}');
      }
    });
    final journal = store.journal;
    journal.transaction(() {
      for (var i = 0; i < intents; i++) {
        journal.put(
          IntentRow(
            id: IntentId('intent-$i-${'x' * 40}'),
            type: const IntentType('spend'),
            date: Day.stored(20260101 + i % 28),
            seq: i,
            streams: ['stream-$i'],
          ),
          [
            for (final (line, account, amount) in [
              (0, const AccountId('bank'), -100 - i),
              (1, const AccountId('food'), 100 + i),
            ])
              Posting(
                intent: IntentId('intent-$i-${'x' * 40}'),
                line: line,
                account: account,
                amount: amount,
                currency: const CurrencyCode('USD'),
                date: Day.stored(20260101 + i % 28),
                seq: i,
                quantity: BigInt.zero,
                sub: 'sub-$i',
              ),
          ],
        );
      }
      journal.keepMark((rules: 5, revision: store.revision));
      journal.keepChecked((
        rules: 5,
        revision: store.revision,
        build: 1,
        day: 2,
      ));
    });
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
    expect(store.journal.mark, isNull);
    expect(store.journal.checked, isNull);
    expect(store.meta(journalDroppedKey), isNull, reason: 'room given back');
    expect(store.revision, revision, reason: 'the records did not change');
    expect([for (final r in store.rows()) (r.shelf, r.id, r.body)], rows);
    expect(store.integrityCheck(), 'ok');
    expect(
      size(),
      lessThan(before ~/ 2),
      reason: 'the journal took most of the file ($before bytes)',
    );

    // Still the ledger's own file, under its key, the tables made again
    // as every opening makes them.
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
    expect(store.journal.mark, isNull, reason: 'the journal is let go');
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

  test('the journal posted again after it was let go is the records\' own, '
      'as a version before D174 would post it', () async {
    keptByEarlierVersion(intents: 10);
    await store.letGoJournalApart();
    final journal = store.journal;
    journal.transaction(() {
      journal.put(
        IntentRow(
          id: const IntentId('again'),
          type: const IntentType('spend'),
          date: Day.stored(20260105),
          seq: 1,
          streams: const [],
        ),
        [
          Posting(
            intent: const IntentId('again'),
            line: 0,
            account: const AccountId('bank'),
            amount: -5,
            currency: const CurrencyCode('USD'),
            date: Day.stored(20260105),
            seq: 1,
            quantity: BigInt.zero,
            sub: '',
          ),
        ],
      );
      journal.keepMark((rules: 5, revision: store.revision));
    });
    expect(journal.postingsOfIntent(const IntentId('again')), hasLength(1));
    expect(journal.mark, (rules: 5, revision: store.revision));
  });
}
