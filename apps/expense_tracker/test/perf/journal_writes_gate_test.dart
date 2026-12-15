import 'dart:io';
import 'dart:typed_data';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

/// The transactions a person's action commits to the store, the journal
/// kept beside the records (review 144 R144-4, R144-5). Each is synced to
/// the disk (`synchronous=FULL`) on the screen's isolate: 2–30 ms on a
/// phone, none on a desktop, so they are counted, not timed. The store's
/// connection is exclusive, so the count is read from the write-ahead
/// log's own frame headers: a frame with a database size set ends a
/// transaction.
///
/// Before: a record 2, one taken away 4 and 20 picked and taken away 23,
/// the journal taking each away in a transaction of its own; and every
/// save wrote the journal's whole account table again. Counts, not times:
/// the same on any machine.
void main() {
  test('one action, the fewest transactions; the accounts written only '
      'when they change', () async {
    final dir = Directory.systemTemp.createTempSync('journal-writes-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/ledger.db');
    final store = EncryptedDatabase.open(
      file,
      StorageKey(List<int>.generate(32, (i) => i * 7 % 256)),
    );
    addTearDown(store.close);
    final source = SqlLedgerDataSource(store, keepsJournal: true);
    final ledger = await source.load();
    await source.journal.settled;
    ledger.accountCommands
      ..addAccount(const Account('bank', '銀行', AccountKind.bank, 100000))
      ..addAccount(const Account('cash', '現金', AccountKind.cash, 0));
    // A tree of a few pages: the journal's account of each.
    for (var i = 0; i < 100; i++) {
      ledger.accountCommands.addAccount(
        Account('a$i', '第 $i 個帳戶，名稱寫得長一點', AccountKind.bank, 0),
      );
    }
    final today = ledger.today;
    Entry entry(String id, int i) => Entry(
      id: id,
      date: today.subtract(Duration(days: i % 400)),
      type: EntryType.expense,
      amount: 40 + i,
      account: i.isEven ? 'bank' : 'cash',
      category: '飲食',
    );
    ledger.entryCommands.addAll([
      for (var i = 0; i < 200; i++) entry('b$i', i),
    ]);
    await ledger.settled;
    await source.journal.settled;

    final wal = File('${file.path}-wal');
    // What [run] committed: (transactions, pages). Asked again, the k-th
    // time, should the log be started over meanwhile (after a
    // checkpoint), which loses the count.
    Future<(int, int)> action(void Function(int k) run) async {
      for (var k = 0; ; k++) {
        final (frames, commits, salt) = _walNow(wal);
        run(k);
        await ledger.settled;
        await source.journal.settled;
        final (framesNow, commitsNow, saltNow) = _walNow(wal);
        if (saltNow == salt) return (commitsNow - commits, framesNow - frames);
        expect(k, lessThan(3), reason: 'the log started over each time');
      }
    }

    final (added, addedPages) = await action(
      (k) => ledger.entryCommands.add(entry('new$k', 3)),
    );
    final (removed, _) = await action(
      (k) => ledger.entryCommands.remove('b$k'),
    );
    final (picked, _) = await action(
      (k) => ledger.entryCommands.removeAll([
        for (var i = 0; i < 20; i++) 'b${10 + 20 * k + i}',
      ]),
    );
    // The records, then the journal. Taken away, the trash's clock is
    // set too (its own write).
    expect(added, 2, reason: 'one record');
    expect(removed, lessThanOrEqualTo(3), reason: 'one taken away');
    expect(picked, lessThanOrEqualTo(3), reason: '20 picked, taken away');
    // One record without the journal's accounts written again: the
    // record and its index, the journal's intent, postings, sums and
    // mark. The accounts (a page for every 30 or so) written each time
    // made it 23.
    expect(addedPages, lessThanOrEqualTo(15), reason: 'pages of one record');
  });
}

/// The frames of the log's current generation, how many of them end a
/// transaction, and the generation's salt.
(int, int, int) _walNow(File wal) {
  if (!wal.existsSync()) return (0, 0, 0);
  final bytes = wal.readAsBytesSync();
  if (bytes.length < 32) return (0, 0, 0);
  final view = ByteData.sublistView(bytes);
  final page = view.getUint32(8);
  final salt1 = view.getUint32(16);
  final salt2 = view.getUint32(20);
  var frames = 0;
  var commits = 0;
  for (var at = 32; at + 24 + page <= bytes.length; at += 24 + page) {
    if (view.getUint32(at + 8) != salt1 || view.getUint32(at + 12) != salt2) {
      break;
    }
    frames++;
    if (view.getUint32(at + 4) != 0) commits++;
  }
  return (frames, commits, salt1);
}
