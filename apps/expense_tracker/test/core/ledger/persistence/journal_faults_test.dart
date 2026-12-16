import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_faults.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_rebuild.dart'
    show Owed;
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/problem_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart' show IntentId, MemoryPostingStore;
import 'package:storage/storage.dart';

/// PRF-06: a phone found full while the journal is posted afresh is told
/// once, and the posting is not tried again and again.
void main() {
  late Directory directory;
  late File file;
  final key = StorageKey.random();
  final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 20, 9)));

  setUp(() {
    directory = Directory.systemTemp.createTempSync('journal-full-');
    file = File('${directory.path}/ledger.db');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  /// A book of [count] entries kept with no journal, so that the next
  /// opening with one posts the whole book afresh.
  Future<void> book(int count) async {
    final store = EncryptedDatabase.open(file, key);
    final ledger = await SqlLedgerDataSource(store, clock: clock).load();
    final cash = ledger.accounts.all.first;
    ledger.entryCommands.addAll([
      for (var i = 0; i < count; i++)
        Entry(
          id: ledger.newId(),
          date: DateTime.utc(2026, 10, 1 + i % 19),
          type: EntryType.expense,
          amount: 10 + i,
          account: cash.id,
          category: '飲食日常',
        ),
    ]);
    await ledger.settled;
    store.close();
  }

  test(
    'the whole journal posted on a full phone: told once, held for the '
    'run, the book still opens; with room made, posted at the next run',
    () async {
      await book(400);
      final pages = file.lengthSync() ~/ EncryptedDatabase.pageSize;
      // The records fit, and a few pages more; the journal does not.
      var store = EncryptedDatabase.open(file, key, pageLimit: pages + 4);
      var told = 0;
      var source = SqlLedgerDataSource(store, clock: clock, keepsJournal: true)
        ..journalFaults.full = () => told++;
      var ledger = await source.load();
      await source.journal.settled;
      expect(told, 1);
      expect(source.journalFaults.held, isTrue);
      expect(ledger.entries.all, hasLength(400));
      // Opened again this run (as after a sign-in): not posted again.
      ledger = await source.load();
      await source.journal.settled;
      expect(told, 1);
      expect(ledger.entries.all, hasLength(400));
      store.close();

      // A later run, room made: posted.
      store = EncryptedDatabase.open(file, key);
      source = SqlLedgerDataSource(store, clock: clock, keepsJournal: true)
        ..journalFaults.full = () => told++;
      ledger = await source.load();
      await source.journal.settled;
      expect(told, 1);
      expect(source.journalFaults.held, isFalse);
      expect(
        store.journal.postingsOfIntent(IntentId(ledger.entries.all.first.id)),
        isNotEmpty,
      );
      store.close();
    },
  );

  test('review 119: a change the journal failed to post holds it: the next '
      'change kept does not move its mark past the one missing, and the '
      'next opening posts the book afresh', () async {
    final today = DateTime.utc(2026, 10, 20);
    Entry spend(String id, int amount) => Entry(
      id: id,
      date: today,
      type: EntryType.expense,
      amount: amount,
      account: 'bank',
      category: '飲食',
    );
    final ledger = Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: [spend('a', 100)],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final store = MemoryPostingStore();
    var revision = 1;
    var fails = false;
    final errors = <Object>[];
    JournalKeeper keeper() => JournalKeeper(
      store: store,
      revision: () => revision,
      entrySeqs: () => {
        for (final (i, e) in ledger.entries.all.indexed) e.id: i + 1,
      },
      recordOf: (id) {
        if (fails) throw StateError('disk');
        return switch (ledger.entries.byId(id)) {
          final e? => (entry: e, seq: ledger.entries.length),
          null => null,
        };
      },
      isOpen: () => true,
      fault: errors.add,
      compares: false,
    );
    final first = keeper()..open(ledger);
    await first.settled;
    expect(store.mark, (rules: journalRules, revision: 1));
    // A change the journal fails to post.
    ledger.entryCommands.add(spend('b', 200));
    revision = 2;
    fails = true;
    first.kept(WriteBatch(entries: [ledger.entries.byId('b')!]));
    await first.settled;
    expect(errors, hasLength(1));
    // The next change posts well, but the journal lacks the one before.
    fails = false;
    ledger.entryCommands.add(spend('c', 300));
    revision = 3;
    first.kept(WriteBatch(entries: [ledger.entries.byId('c')!]));
    await first.settled;
    expect(store.mark, (rules: journalRules, revision: 1));
    expect(store.intent(const IntentId('c')), isNull);
    // The next opening: posted afresh, both changes in it.
    final again = keeper()..open(ledger);
    await again.settled;
    expect(again.lastReplay, isNotNull);
    expect(store.mark, (rules: journalRules, revision: 3));
    expect(store.intent(const IntentId('b')), isNotNull);
    expect(store.intent(const IntentId('c')), isNotNull);
  });

  test('review 126 LOW-2: with what each change owes noted, a catch-up '
      'that fails the same way at every opening posts the book afresh '
      'instead', () async {
    final today = DateTime.utc(2026, 10, 20);
    Entry spend(String id, int amount) => Entry(
      id: id,
      date: today,
      type: EntryType.expense,
      amount: amount,
      account: 'bank',
      category: '飲食',
    );
    final ledger = Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: [spend('a', 100)],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final store = MemoryPostingStore();
    var revision = 1;
    // What each change noted in its own transaction (`oweJournal`).
    final noted = <int, List<Owed>>{};
    final errors = <Object>[];
    JournalKeeper keeper() => JournalKeeper(
      store: store,
      revision: () => revision,
      entrySeqs: () => {
        for (final (i, e) in ledger.entries.all.indexed) e.id: i + 1,
      },
      recordOf: (id) {
        // Read back, `b` fails every time.
        if (id == 'b') throw StateError('unreadable');
        return switch (ledger.entries.byId(id)) {
          final e? => (entry: e, seq: ledger.entries.orderOf(id) + 1),
          null => null,
        };
      },
      isOpen: () => true,
      fault: errors.add,
      owed: (after, upTo) {
        if (upTo < after) return null;
        final owed = <Owed>[];
        for (var r = after + 1; r <= upTo; r++) {
          owed.addAll(noted[r] ?? (throw StateError('not noted')));
        }
        return owed;
      },
      compares: false,
    );
    final first = keeper()..open(ledger);
    await first.settled;
    expect(store.mark, (rules: journalRules, revision: 1));
    ledger.entryCommands.add(spend('b', 200));
    revision = 2;
    noted[2] = [(shelf: '', id: ''), (shelf: 'entry', id: 'b')];
    first.kept(WriteBatch(entries: [ledger.entries.byId('b')!]));
    await first.settled;
    expect(errors, hasLength(1));
    expect(store.mark, (rules: journalRules, revision: 1));
    // The next opening finds every change since its mark noted, and
    // catching up fails as the change did: posted afresh, not left behind.
    final again = keeper()..open(ledger);
    await again.settled;
    expect(again.lastReplay, isNotNull);
    expect(store.mark, (rules: journalRules, revision: 2));
    expect(store.intent(const IntentId('b')), isNotNull);
  });

  test('JournalFaults: a full phone holds and tells; other faults do not', () {
    var told = 0;
    final faults = JournalFaults()..full = () => told++;
    faults(StateError('other'));
    expect(faults.held, isFalse);
    faults.check();
    faults(SqliteException(extendedResultCode: 13, message: 'full'));
    expect(faults.held, isTrue);
    expect(told, 1);
    expect(faults.check, throwsA(isA<JournalHeld>()));
  });

  test('the note asks for room and says to open the app again', () {
    expect(QuietStep.journalFull.note, contains('空間不足'));
    expect(QuietStep.journalFull.note, contains('重新打開'));
  });
}
