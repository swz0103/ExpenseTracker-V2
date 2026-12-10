import 'dart:io';

import 'package:kernel/kernel.dart';
import 'package:storage/storage.dart';
import 'package:test/test.dart';

const twd = CurrencyCode('TWD');
const bank = AccountId('bank');

Posting p(String intent, int amount, int ymd) => Posting(
  intent: IntentId(intent),
  line: 0,
  account: bank,
  amount: amount,
  currency: twd,
  date: Day.stored(ymd),
  seq: 0,
  quantity: BigInt.zero,
);

IntentRow row(String id, int ymd) => IntentRow(
  id: IntentId(id),
  type: const IntentType('t'),
  date: Day.stored(ymd),
  seq: 0,
  streams: const [],
);

/// What the journal owes the records (PRF-08), and reads bounded by day.
void main() {
  late Directory directory;
  late EncryptedDatabase store;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('journal-owed-');
    store = EncryptedDatabase.open(
      File('${directory.path}/ledger.db'),
      StorageKey.random(),
    );
  });

  tearDown(() {
    store.close();
    directory.deleteSync(recursive: true);
  });

  test('each write notes what it owes the journal under its own revision; '
      'known only when every revision since the mark noted', () {
    store.journal.keepMark((rules: 1, revision: store.revision));
    final from = store.revision;
    store.write(
      (w) => w
        ..put('entry', 'a', '{}')
        ..owe('', '')
        ..owe('entry', 'a'),
    );
    store.write(
      (w) => w
        ..put('entry', 'b', '{}')
        ..owe('', '')
        ..owe('entry', 'b')
        ..owe('entry', 'a'),
    );
    expect(store.revision, from + 2);
    expect(store.journal.owed(after: from, upTo: store.revision), {
      (shelf: '', id: ''),
      (shelf: 'entry', id: 'a'),
      (shelf: 'entry', id: 'b'),
    });
    expect(store.journal.owed(after: from + 1, upTo: store.revision), {
      (shelf: '', id: ''),
      (shelf: 'entry', id: 'b'),
      (shelf: 'entry', id: 'a'),
    });

    // A write that noted nothing: what it owes is not known.
    store.write((w) => w.put('entry', 'c', '{}'));
    expect(store.journal.owed(after: from, upTo: store.revision), isNull);

    // The mark moved: what it covers is let go.
    store.journal.keepMark((rules: 1, revision: store.revision));
    expect(store.journal.owed(after: from, upTo: from + 2), isNull);
    expect(
      store.journal.owed(after: store.revision, upTo: store.revision),
      isEmpty,
    );
  });

  test('review 126 LOW-3: a mark ahead of the records is not trusted', () {
    store.write((w) => w.owe('', ''));
    final now = store.revision;
    expect(store.journal.owed(after: now, upTo: now), isEmpty);
    expect(store.journal.owed(after: now + 1, upTo: now), isNull);
  });

  test('a forgotten mark forgets what was owed', () {
    store.journal.keepMark((rules: 1, revision: store.revision));
    final from = store.revision;
    store.write(
      (w) => w
        ..owe('', '')
        ..owe('entry', 'a'),
    );
    store.journal.forgetMark();
    expect(store.journal.owed(after: from, upTo: store.revision), isNull);
  });

  test('day sums and postings read from and until a day', () {
    final sql = store.journal;
    sql.put(row('a', 20260101), [p('a', 1, 20260101)]);
    sql.put(row('b', 20260201), [p('b', 2, 20260201)]);
    sql.put(row('c', 20260301), [p('c', 4, 20260301)]);
    List<int> sums({Day? from, Day? until}) => [
      for (final (_, sum) in sql.daySums(bank, from: from, until: until)) sum,
    ];
    expect(sums(), [1, 2, 4]);
    expect(sums(from: Day.stored(20260115)), [2, 4]);
    expect(sums(until: Day.stored(20260201)), [1, 2]);
    expect(sums(from: Day.stored(20260201), until: Day.stored(20260201)), [2]);
    expect(
      [
        for (final x in sql.postingsOf(bank, from: Day.stored(20260201)))
          x.amount,
      ],
      [2, 4],
    );
    expect(
      [
        for (final x in sql.postingsOf(
          bank,
          from: Day.stored(20260115),
          before: (date: Day.stored(20260301), seq: 0),
        ))
          x.amount,
      ],
      [2],
    );
  });
}
