import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/trash_clock_kept.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:storage/storage.dart';

import 'awkward_book.dart';

/// PRF-08: the app stopped between a save and the journal's update
/// leaves the journal behind its records by that save. The save noted
/// what it kept in its own transaction; the next opening posts that
/// alone, not the whole book afresh, and is in parity.
void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('catch-up-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  EncryptedDatabase reopen() =>
      EncryptedDatabase.open(File('${scratch.path}/kept.db'), keptKey);

  Future<(Ledger, SqlLedgerDataSource)> openWithJournal(
    EncryptedDatabase store,
  ) async {
    final source = SqlLedgerDataSource(
      store,
      clock: keptClock,
      keepsJournal: true,
    );
    final ledger = await source.load();
    await source.journal.settled;
    return (ledger, source);
  }

  /// Keeps [batch] and closes [store] before the journal takes it up, as
  /// when the app is stopped there: the write is made, the journal's
  /// update queued behind it and let go as the store closes.
  Future<void> keptThenStopped(
    SqlLedgerDataSource source,
    EncryptedDatabase store,
    WriteBatch batch,
  ) async {
    await source.keep(batch);
    store.close();
    await source.journal.settled;
  }

  test('a save the journal did not take up is posted alone as the book '
      'opens, in parity', () async {
    final first = keptStore(scratch);
    final (ledger, source) = await openWithJournal(first);
    final pay = ledger.entries.byId('pay')!;
    final marked = first.journal.mark!;
    await keptThenStopped(
      source,
      first,
      WriteBatch(
        entries: [
          pay.inGroup(pay.group, amount: pay.amount + 1000),
          Entry(
            id: 'late',
            date: pay.date,
            type: EntryType.expense,
            amount: 70,
            account: pay.account,
            category: '飲食',
          ),
        ],
        dropped: const [(Collection.entry, 'hidden')],
      ),
    );

    final store = reopen();
    addTearDown(store.close);
    expect(store.journal.mark, marked, reason: 'left behind');
    expect(store.revision, marked.revision + 1);
    expect(
      store.journal.owed(after: marked.revision, upTo: store.revision),
      containsAll([
        (shelf: 'entry', id: 'pay'),
        (shelf: 'entry', id: 'late'),
        (shelf: 'entry', id: 'hidden'),
      ]),
    );
    final (again, opened) = await openWithJournal(store);
    expect(opened.journal.lastReplay, isNull, reason: 'not posted afresh');
    expect(store.journal.mark, (rules: journalRules, revision: store.revision));
    expect(opened.journal.lastParity, isA<InParity>());
    expect(store.journal.intent(const IntentId('hidden')), isNull);
    expect(store.journal.intent(const IntentId('late')), isNotNull);
    final paid = store.journal
        .postingsOfIntent(const IntentId('pay'))
        .where((p) => p.amount > 0)
        .fold(0, (sum, p) => sum + p.amount);
    expect(paid, again.entries.byId('pay')!.amount);
    // What was owed is let go as the mark moves past it.
    expect(
      store.journal.owed(after: marked.revision, upTo: store.revision),
      isNull,
    );
  });

  test('a refund changed: the purchase it gave back is owed too, and its '
      'other refunds posted again with it', () async {
    final first = keptStore(scratch);
    final (ledger, source) = await openWithJournal(first);
    final marked = first.journal.mark!;
    // `back` gives back part of `shoes`; taken away, `shoes` is owed.
    expect(ledger.entries.byId('back')!.refundOf, 'shoes');
    await keptThenStopped(
      source,
      first,
      WriteBatch(dropped: const [(Collection.entry, 'back')]),
    );
    final store = reopen();
    addTearDown(store.close);
    expect(
      store.journal.owed(after: marked.revision, upTo: store.revision),
      contains((shelf: 'entry', id: 'shoes')),
    );
    final (_, opened) = await openWithJournal(store);
    expect(opened.journal.lastReplay, isNull);
    expect(opened.journal.lastParity, isA<InParity>());
  });

  test('posted afresh as before when what the journal lacks is not known '
      'by entries alone', () async {
    // An account changed.
    var store = keptStore(scratch);
    var (ledger, source) = await openWithJournal(store);
    final bank = ledger.accounts.byId('bank')!;
    await keptThenStopped(
      source,
      store,
      WriteBatch(accounts: [bank.copyWith(name: '銀行二')]),
    );
    store = reopen();
    (ledger, source) = await openWithJournal(store);
    expect(source.journal.lastReplay, isNotNull);
    expect(source.journal.lastParity, isA<InParity>());

    // A change written without a note (an older version, a change written
    // apart) after one with: what it kept is not known.
    final pay = ledger.entries.byId('pay')!;
    await keptThenStopped(
      source,
      store,
      WriteBatch(entries: [pay.inGroup(pay.group, amount: pay.amount + 1)]),
    );
    store = reopen();
    addTearDown(store.close);
    final row = store.row('entry', 'fee')!;
    store.write((w) => w.put('entry', 'fee', row.body));
    final (_, last) = await openWithJournal(store);
    expect(last.journal.lastReplay, isNotNull);
    expect(last.journal.lastParity, isA<InParity>());
    expect(store.journal.mark, (rules: journalRules, revision: store.revision));
  });

  test('WP4-B3: a trash record kept again and the trash count kept are '
      'owed or not counted, so the book still catches up alone', () async {
    final first = keptStore(scratch);
    final (ledger, source) = await openWithJournal(first);
    expect(ledger.entryCommands.remove('pay'), isNotNull);
    await ledger.settled;
    await source.journal.settled;
    final trashed = ledger.trash.all.single;
    final marked = first.journal.mark!;
    expect(marked.revision, first.revision);
    // A trash record kept again (as a rename of what it names does).
    await keptThenStopped(
      source,
      first,
      WriteBatch(
        trash: [
          Trashed(
            trashed.entry,
            trashed.on.subtract(const Duration(days: 3)),
            order: trashed.order,
            letGo: trashed.letGo,
            spentOn: trashed.spentOn,
          ),
        ],
      ),
    );

    final store = reopen();
    addTearDown(store.close);
    expect(store.revision, marked.revision + 1);
    expect(store.journal.owed(after: marked.revision, upTo: store.revision), [
      (shelf: '', id: ''),
    ], reason: 'owed, with nothing the journal reads');
    // The trash clock keeps itself apart, not counted as a change.
    store.write((w) => w.setMeta(trashElapsedKey, 0), counts: false);
    expect(store.revision, marked.revision + 1);
    final (again, opened) = await openWithJournal(store);
    expect(opened.journal.lastReplay, isNull, reason: 'not posted afresh');
    expect(opened.journal.lastParity, isA<InParity>());
    expect(store.journal.mark, (rules: journalRules, revision: store.revision));
    expect(again.trash.all.single.entry.id, 'pay');
    expect(store.journal.intent(const IntentId('pay')), isNull);
  });

  test(
    'review 126 LOW-4: an entry expiring from the trash as the book '
    'opens is noted as owing nothing: caught up, not posted afresh',
    () async {
      final store = keptStore(scratch);
      final (ledger, source) = await openWithJournal(store);
      ledger.entryCommands.remove('fee');
      await ledger.settled;
      await source.journal.settled;
      expect(source.journal.lastParity, isA<InParity>());
      final kept = store.revision;
      expect(store.journal.mark, (rules: journalRules, revision: kept));
      // 31 days counted since it was deleted, as if: it expires at the
      // next opening. The count moved without a change of the book, as
      // the trash's count keeps itself.
      final row = jsonDecode(store.row('trash', 'fee')!.body) as Map;
      final at = row['at']! as int;
      store.write(
        (w) =>
            w.setMeta(trashElapsedKey, at + 31 * Duration.millisecondsPerDay),
        counts: false,
      );
      store.close();

      final again = reopen();
      addTearDown(again.close);
      final (opened, reading) = await openWithJournal(again);
      expect(again.revision, kept + 1, reason: 'the expired entry let go');
      expect(again.row('trash', 'fee'), isNull);
      expect(opened.trash.all.any((t) => t.entry.id == 'fee'), isFalse);
      expect(reading.journal.lastReplay, isNull, reason: 'not posted afresh');
      expect(again.journal.mark, (rules: journalRules, revision: kept + 1));
      expect(reading.journal.lastParity, isA<InParity>());
    },
  );

  test('review 126 LOW-3: a mark ahead of the records is not trusted: the '
      'book is posted afresh', () async {
    final store = keptStore(scratch);
    await openWithJournal(store);
    final now = store.revision;
    store.journal.transaction(
      () => store.journal.keepMark((rules: journalRules, revision: now + 3)),
    );
    store.close();
    final again = reopen();
    addTearDown(again.close);
    final (_, source) = await openWithJournal(again);
    expect(source.journal.lastReplay, isNotNull);
    expect(again.journal.mark, (rules: journalRules, revision: now));
    expect(source.journal.lastParity, isA<InParity>());
  });
}
