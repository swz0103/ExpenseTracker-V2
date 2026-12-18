import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/old_journal.dart';
import 'package:storage/storage.dart';

import '../review/awkward_book.dart';

/// D174 (ADR-0014 option B): the app keeps no journal of postings. A book
/// an earlier version kept one beside opens as it was, and that journal
/// is let go on a worker after the opening, its room given back; opened
/// again, nothing is left to do.
void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('let-go-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  EncryptedDatabase reopen() {
    final store = EncryptedDatabase.open(
      File('${scratch.path}/kept.db'),
      keptKey,
    );
    addTearDown(store.close);
    return store;
  }

  /// Every account's balance and the book's records, as the screens read
  /// them.
  Object figures(Ledger ledger) => [
    for (final a in ledger.accounts.all)
      (a.id, ledger.balanceService.balance(a.id)),
    ledger.entries.length,
    ledger.balanceService.netWorthAt(keptClock.today().asUtcMidnight),
  ];

  /// The kept book with the journal a version before D174 kept beside
  /// it, an intent for each entry, then closed: as a phone holds it when
  /// this version is installed. Its figures, as opened before.
  Future<Object> keptWithJournal() async {
    final store = keptStore(scratch);
    final seen = figures(
      await SqlLedgerDataSource(store, clock: keptClock).load(),
    );
    keepOldJournal(store, intents: store.rows(shelf: 'entry').length);
    expect(store.meta('journal.rules'), isNotNull);
    expect(store.holdsJournal, isTrue);
    store.close();
    return seen;
  }

  test('the journal an earlier version kept is let go as the book opens, '
      'the book and its figures as they were', () async {
    final seen = await keptWithJournal();

    final store = reopen();
    final rows = [for (final r in store.rows()) (r.shelf, r.id, r.body)];
    final source = SqlLedgerDataSource(store, clock: keptClock);
    final ledger = await source.load();
    expect(figures(ledger), seen, reason: 'opened as it was meanwhile');
    await source.journalLetGo;

    expect(store.holdsJournal, isFalse);
    expect(store.meta('journal.rules'), isNull);
    expect(store.integrityCheck(), 'ok');
    expect([for (final r in store.rows()) (r.shelf, r.id, r.body)], rows);
    expect(figures(ledger), seen);

    // A save after it is kept, and owes the journal nothing.
    final pay = ledger.entries.byId('pay')!;
    await source.keep(
      WriteBatch(entries: [pay.inGroup(pay.group, amount: pay.amount + 1)]),
    );
    expect(store.holdsJournal, isFalse, reason: 'no journal_owed row');

    // Opened again, as each time the app opens: nothing left to do.
    store.close();
    final again = reopen();
    final next = SqlLedgerDataSource(again, clock: keptClock);
    final reopened = await next.load();
    await next.journalLetGo;
    expect(again.holdsJournal, isFalse);
    expect(reopened.entries.byId('pay')!.amount, pay.amount + 1);
    expect(again.integrityCheck(), 'ok');
  });

  test('the book opened again while the journal is being let go waits for '
      'it, and opens as it was', () async {
    final seen = await keptWithJournal();
    final store = reopen();
    final source = SqlLedgerDataSource(store, clock: keptClock);
    await source.load();
    // Opened again as the letting go runs on its worker, as after an
    // import or the lock screen: it waits, never finds the store busy.
    for (var turn = 0; !store.busyApart; turn++) {
      expect(turn, lessThan(10000), reason: 'the letting go never began');
      await Future<void>.delayed(Duration.zero);
    }
    final again = await source.load();
    expect(figures(again), seen);
    await source.journalLetGo;
    expect(store.holdsJournal, isFalse);
  });

  test('an opening that finds the store closed before the journal is let go '
      'still opens, and the next opening lets it go', () async {
    await keptWithJournal();
    final store = reopen();
    final source = SqlLedgerDataSource(store, clock: keptClock);
    final ledger = await source.load();
    // Closed in the very turn the letting go started: it is let go or
    // left, never thrown.
    store.close();
    await source.journalLetGo;
    expect(ledger.entries.byId('pay'), isNotNull);

    final again = reopen();
    final next = SqlLedgerDataSource(again, clock: keptClock);
    await next.load();
    await next.journalLetGo;
    expect(again.holdsJournal, isFalse);
  });
}
