import 'dart:io';

import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

import 'awkward_book.dart';

/// D174 (ADR-0014 option B): the app keeps no journal of postings. A book
/// an earlier version kept one beside opens as it was, and that journal
/// is let go on a worker after the opening, its room given back; opened
/// again, nothing is left to do. Kept again (`keepsJournal: true`), the
/// book is posted afresh (D49) and in parity.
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

  /// The kept book, opened once by a version that kept its journal, then
  /// closed: as a phone holds it when this version is installed.
  Future<Object> keptWithJournal() async {
    final store = keptStore(scratch);
    final source = SqlLedgerDataSource(
      store,
      clock: keptClock,
      keepsJournal: true,
    );
    final ledger = await source.load();
    await source.journal.settled;
    expect(store.journal.mark, isNotNull);
    expect(store.holdsJournal, isTrue);
    final seen = figures(ledger);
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
    expect(store.journal.mark, isNull);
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

  test('a book whose journal is let go, kept again, is posted afresh and '
      'in parity (D49)', () async {
    await keptWithJournal();
    final store = reopen();
    final source = SqlLedgerDataSource(store, clock: keptClock);
    await source.load();
    await source.journalLetGo;
    expect(store.holdsJournal, isFalse);
    store.close();

    final again = reopen();
    final kept = SqlLedgerDataSource(
      again,
      clock: keptClock,
      keepsJournal: true,
    );
    await kept.load();
    await kept.journal.settled;
    expect(kept.journal.lastReplay, isNotNull, reason: 'posted afresh');
    expect(kept.journal.lastParity, isA<InParity>());
    expect(again.journal.mark, (rules: journalRules, revision: again.revision));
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

  test(
    'a book that kept the journal opens with it kept, nothing let go',
    () async {
      await keptWithJournal();
      final store = reopen();
      final source = SqlLedgerDataSource(
        store,
        clock: keptClock,
        keepsJournal: true,
      );
      await source.load();
      await source.journal.settled;
      await source.journalLetGo;
      expect(store.journal.mark, isNotNull);
      expect(store.holdsJournal, isTrue);
    },
  );
}
