import 'dart:io';

import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

import 'awkward_book.dart';

/// PRF-08, review 126: each kind of save stopped before the journal took
/// it up (a refund of a purchase in instalments added, sent to the trash
/// and back, moved to another purchase and back dated earlier, the
/// purchase dated earlier, an undo, both taken away), then the book
/// opened again: in parity each time, caught up alone, not posted
/// afresh, where what the journal holds allows it.
void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('catch-up-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  EncryptedDatabase reopen() =>
      EncryptedDatabase.open(File('${scratch.path}/kept.db'), keptKey);

  Future<(Ledger, SqlLedgerDataSource)> openWith(EncryptedDatabase s) async {
    final source = SqlLedgerDataSource(s, clock: keptClock, keepsJournal: true);
    final ledger = await source.load();
    await source.journal.settled;
    return (ledger, source);
  }

  Entry refund(String id, String of, DateTime date) => Entry(
    id: id,
    date: date,
    type: EntryType.income,
    amount: 2000,
    account: 'card',
    category: '居家',
    refundOf: of,
  );

  test('each save stopped, then caught up alone and in parity', () async {
    var store = keptStore(scratch);
    var (ledger, source) = await openWith(store);
    final tv = ledger.entries.byId('tv')!;
    final steps = <String, WriteBatch Function(Ledger)>{
      'refund of tv': (_) => WriteBatch(
        entries: [refund('tvback', 'tv', DateTime.utc(2026, 10, 1))],
      ),
      'refund to trash': (l) => WriteBatch(
        trash: [Trashed(l.entries.byId('tvback')!, DateTime.utc(2026, 10, 4))],
        dropped: const [(Collection.entry, 'tvback')],
      ),
      'refund back from trash': (_) => WriteBatch(
        entries: [refund('tvback', 'tv', DateTime.utc(2026, 10, 1))],
        dropped: const [(Collection.trash, 'tvback')],
      ),
      'refund moved to shoes': (_) => WriteBatch(
        entries: [refund('tvback', 'shoes', DateTime.utc(2026, 10, 1))],
      ),
      'refund moved back to tv, dated earlier': (_) => WriteBatch(
        entries: [refund('tvback', 'tv', DateTime.utc(2026, 9, 20))],
      ),
      'tv redated earlier': (_) => WriteBatch(
        entries: [
          Entry(
            id: 'tv',
            date: DateTime.utc(2026, 8, 30),
            type: tv.type,
            amount: tv.amount,
            account: tv.account,
            category: tv.category,
            installments: tv.installments,
          ),
        ],
      ),
      'tv put back (undo)': (_) => WriteBatch(entries: [tv], putBack: true),
      'tv taken away with its refund': (_) => WriteBatch(
        dropped: const [(Collection.entry, 'tvback'), (Collection.entry, 'tv')],
      ),
    };
    for (final MapEntry(key: what, value: make) in steps.entries) {
      await source.keep(make(ledger));
      store.close();
      await source.journal.settled;
      store = reopen();
      (ledger, source) = await openWith(store);
      expect(source.journal.lastParity, isA<InParity>(), reason: what);
      // Taken away together, the purchase's instalments left followers
      // the journal holds stale: posted afresh, the safe way (`_apply`).
      if (what != 'tv taken away with its refund') {
        expect(source.journal.lastReplay, isNull, reason: what);
      }
    }
    store.close();
  });
}
