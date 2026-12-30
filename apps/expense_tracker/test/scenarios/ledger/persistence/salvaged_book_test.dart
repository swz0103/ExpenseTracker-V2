import 'dart:io';
import 'dart:typed_data';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

import '../../../support/state_fingerprint.dart' show stats;

/// A book restored from a damaged backup is one no page ever made: records
/// of accounts, categories and stocks that are gone. Whichever part of the
/// backup is lost, the rest must open and every figure be worked out.
void main() {
  final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 4, 4)));
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('salvaged-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  EncryptedDatabase open(String name) {
    final store = EncryptedDatabase.open(
      File('${scratch.path}/$name.db'),
      StorageKey.random(),
    );
    addTearDown(store.close);
    return store;
  }

  /// [bytes] with one bit flipped in the middle of frame [n], the header 0.
  Uint8List damaged(Uint8List bytes, int n) {
    var at = 8;
    int length() => ByteData.sublistView(bytes, at, at + 4).getUint32(0);
    for (var i = 0; i < n; i++) {
      at += 4 + length();
    }
    return Uint8List.fromList(bytes)..[at + 4 + length() ~/ 2] ^= 1;
  }

  test('whichever two records of a backup are damaged, the rest opens and '
      'every figure is worked out', () async {
    // The book each version keeps: every kind of record, in its less
    // usual forms too.
    final vault = Directory('${scratch.path}/vault')..createSync();
    for (final f in Directory('test/fixtures/books/0.25.0/vault').listSync()) {
      (f as File).copySync('${vault.path}/${f.uri.pathSegments.last}');
    }
    final book = await LedgerVault(
      vault,
      codec: KeyringCodec(minimumPassword: 6),
    ).unlockWithPassword('fixture password');
    addTearDown(book.close);
    final file = File('${scratch.path}/b.etbk');
    final header = await LedgerBackup.write(
      store: book.store,
      keys: book.keys,
      file: file,
      backupId: 'b',
      createdAt: DateTime.utc(2026, 12, 30),
      chunkSize: 2,
    );
    final whole = file.readAsBytesSync();
    final chunks = (header.rows / 2).ceil();
    expect(chunks, greaterThan(15));
    var moved = 0;
    for (var n = 1; n <= chunks; n++) {
      file.writeAsBytesSync(damaged(whole, n));
      final into = open('s$n');
      final loss = await LedgerBackup.restore(
        file: file,
        keys: book.keys,
        into: into,
        accept: SqlLedgerDataSource.check,
        salvage: true,
      );
      expect(loss.rows, inInclusiveRange(1, 2), reason: 'chunk $n');
      SqlLedgerDataSource.checkRestored(into, partly: true);
      final ledger = await SqlLedgerDataSource(into, clock: clock).load();
      expect(ledger.problem.value, isNull, reason: 'chunk $n');
      expect(stats(ledger), isNotEmpty);
      // No record of an account that is gone: it is moved, and shows.
      for (final e in ledger.entries.all) {
        expect(
          ledger.accounts.contains(e.account),
          isTrue,
          reason: 'chunk $n $e',
        );
        if (e.account == missingAccountId || e.to == missingAccountId) moved++;
      }
      // And it goes on: a record added, kept and read again.
      ledger.entryCommands.add(
        Entry(
          id: 'after',
          date: ledger.today,
          type: EntryType.expense,
          amount: 10,
          account: ledger.accounts.all.first.id,
        ),
      );
      await ledger.settled;
      expect(ledger.problem.value, isNull, reason: 'chunk $n');
      final again = await SqlLedgerDataSource(into, clock: clock).load();
      expect(stats(again), stats(ledger), reason: 'chunk $n');
    }
    expect(moved, greaterThan(0), reason: 'the accounts were lost once');
  });
}
