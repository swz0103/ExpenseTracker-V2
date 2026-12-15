@Tags(['memory'])
library;

import 'dart:developer' show Service;
import 'dart:io';
import 'dart:isolate' as isolates show Isolate;

import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

import '../support/many_entries_book.dart';
import '../support/memory_peak.dart';

/// The most memory opening a book of 300,000 entries and backing it up
/// take while they run (WP4-L10, PRF-04, PRF-05): the heap of the
/// isolate group and the process's RSS, each the highest seen less the
/// figure before (`peakOf`). Read whole, the book's rows were all alive
/// at once on the worker, the opening's and the backup's alike; read a
/// page at a time, only a page is (thresholds.md, "What opening and a
/// backup take at their peak"). Gated at 300,000 entries: a heap read
/// while work runs holds its garbage until a collection, and when one
/// comes moves the figures by tens of MB; at 100,000 the whole book read
/// at once is not far enough above that, at 300,000 it is.
///
/// Needs the VM service, as `heap_gate_test` does, run by its file alone
/// (`--tags memory` without a file loads every test file first):
/// `MEMORY_GATE=1 flutter test --enable-vmservice
/// test/perf/memory_peak_gate_test.dart`. Without MEMORY_GATE it is
/// skipped; with it and no service, it fails. `MEMORY_GATE_COUNT=100000`
/// measures another size, printed, not gated.
void main() {
  /// The most the opening may take at its peak above where it started,
  /// in MB: heap, RSS.
  const openLimit = (heapMb: 520, rssMb: 560);

  /// The most a backup may take at its peak, in MB: heap, RSS.
  const backupLimit = (heapMb: 180, rssMb: 170);

  final asked = Platform.environment['MEMORY_GATE'] != null;
  final count =
      int.tryParse(Platform.environment['MEMORY_GATE_COUNT'] ?? '') ?? 300000;
  final today = DateTime.utc(2026, 10, 4);

  test(
    'opening and backing up 300,000 entries take no more than they did',
    () async {
      final uri = (await Service.getInfo()).serverWebSocketUri;
      expect(uri, isNotNull, reason: 'run with --enable-vmservice');
      final id = Service.getIsolateId(isolates.Isolate.current)!;
      final dir = Directory.systemTemp.createTempSync('memory-peak-');
      final file = File('${dir.path}/l.db');
      const key =
          'a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5'
          'a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5';
      // Written on an isolate of its own, gone when done.
      final valid = await isolates.Isolate.run(() async {
        final store = EncryptedDatabase.open(file, StorageKey.fromHex(key));
        final valid = await fillManyEntries(
          bookSource(store, today),
          count,
          today,
        );
        store.close();
        return valid;
      });
      expect(valid, isTrue, reason: 'the journal found the book written');
      final store = EncryptedDatabase.open(file, StorageKey.fromHex(key));
      addTearDown(() {
        store.close();
        dir.deleteSync(recursive: true);
      });
      final keys = (await KeyringCodec(
        kdf: PasswordKdf.insecureForTests,
      ).create('correct horse battery')).unlocked;

      // The backup first: what the opening keeps would hide what it takes.
      final (header, backup) = await peakOf(
        uri!,
        id,
        () => LedgerBackup.write(
          store: store,
          keys: keys,
          file: File('${dir.path}/b.etbk'),
          backupId: 'b',
          createdAt: DateTime.utc(2026, 12, 15),
        ),
      );
      expect(header.rows, store.count);
      final (ledger, open) = await peakOf(uri, id, () async {
        final kept = bookSource(store, today);
        final ledger = await kept.load();
        await kept.journal.settled;
        return ledger;
      });
      expect(ledger.entries.length, count);
      // ignore: avoid_print
      print(
        'PEAK ${count ~/ 1000}k: open heap +${open.heapMb} MB, RSS '
        '+${open.rssMb} MB; backup heap +${backup.heapMb} MB, RSS '
        '+${backup.rssMb} MB',
      );
      if (count != 300000) return;
      expect(open.heapMb, lessThanOrEqualTo(openLimit.heapMb));
      expect(open.rssMb, lessThanOrEqualTo(openLimit.rssMb));
      expect(backup.heapMb, lessThanOrEqualTo(backupLimit.heapMb));
      expect(backup.rssMb, lessThanOrEqualTo(backupLimit.rssMb));
    },
    skip: asked ? false : 'MEMORY_GATE=1 and --enable-vmservice to run',
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
