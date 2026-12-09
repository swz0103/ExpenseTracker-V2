import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_faults.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/problem_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart' show IntentId;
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
