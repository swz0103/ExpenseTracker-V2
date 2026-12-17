import 'dart:io';
import 'dart:isolate' as isolates show Isolate;

import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/app/lifecycle_services.dart'
    show keepsJournalInApp;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_rebuild.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/features/import_export/model/ledger_imports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/ledger_import_export.dart' hide addImport;
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

import '../support/held.dart';
import '../support/many_entries_book.dart';

/// WP9-D (PRF-05): the longest the screen's isolate is held while a book
/// of 300,000 entries is exported, imported, restored, posted afresh
/// (the journal rebuilt) and backed up, each as the app does it, and how
/// long each takes in all. A bench, not a gate: one sample of each on a
/// host that is usually shared, printed with the host's load for each
/// (held.dart's witness); the figures and the machine they came from are
/// in thresholds.md ("A book of 300,000 entries on the computer").
/// Slow (about five minutes), so it only runs when asked, at night or by
/// hand:
///
///   BENCH=1 flutter test test/perf/scale_300k_bench_test.dart
///
/// `SIZE=100000` measures another size; `JOURNAL=1` keeps the journal
/// beside the records, as the app did before D174.
/// The file and its write-ahead log, in bytes.
int sizeOf(File file) {
  final log = File('${file.path}-wal');
  return file.lengthSync() + (log.existsSync() ? log.lengthSync() : 0);
}

void main() {
  final asked = Platform.environment['BENCH'] != null;
  final count = int.tryParse(Platform.environment['SIZE'] ?? '') ?? 300000;
  final keepsJournal =
      Platform.environment['JOURNAL'] != null || keepsJournalInApp;
  final today = DateTime.utc(2026, 10, 4);

  test(
    'the longest hold of the screen\'s isolate, $count entries',
    skip: asked ? false : 'BENCH=1 to run',
    timeout: const Timeout(Duration(minutes: 30)),
    () async {
      final dir = Directory.systemTemp.createTempSync('scale-300k-');
      final file = File('${dir.path}/l.db');
      const key =
          'a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5'
          'a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5';
      // The book of the memory gates (`many_entries_book.dart`), written
      // on an isolate of its own before any clock runs.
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
      final stores = [store];
      addTearDown(() {
        for (final s in stores) {
          s.close();
        }
        dir.deleteSync(recursive: true);
      });
      final keys = (await KeyringCodec(
        kdf: PasswordKdf.insecureForTests,
      ).create('correct horse battery')).unlocked;
      final lines = <String>[];
      Future<T> timed<T>(String name, Future<T> Function() run) async {
        final took = Stopwatch()..start();
        late final Stopwatch inner;
        final held = await timeHeld(() {
          inner = Stopwatch()..start();
          return run().whenComplete(inner.stop);
        });
        took.stop();
        lines.add(
          '  ${name.padRight(14)} held ${held.heldUs ~/ 1000} ms of '
          '${inner.elapsedMilliseconds} ms (${held.load}'
          '${held.contended ? ', CONTENDED' : ''})',
        );
        return held.result;
      }

      // 備份: read a page at a time on a worker, sealed there.
      final backup = File('${dir.path}/b.etbk');
      final header = await timed(
        'backup',
        () => LedgerBackup.write(
          store: store,
          keys: keys,
          file: backup,
          backupId: 'scale',
          createdAt: today,
        ),
      );
      expect(header.rows, greaterThan(count));

      // 還原: into an empty store, each chunk's whole pipeline on a
      // worker, checked as the app checks it.
      final into = EncryptedDatabase.open(
        File('${dir.path}/restored.db'),
        StorageKey.random(),
      );
      stores.add(into);
      await timed(
        'restore',
        () => LedgerBackup.restore(
          file: backup,
          keys: keys,
          into: into,
          accept: SqlLedgerDataSource.check,
        ),
      );
      expect(into.count, store.count);

      // 分錄重建: every posting made afresh from the records on workers
      // (the posting rules changed, or the first opening of a version).
      final posted = await timed(
        'rebuild',
        () => store.postApart(
          postingWork(aside: const {}, start: const []),
          mark: (rules: journalRules, revision: store.revision),
        ),
      );
      expect(posted.unposted, isEmpty);

      // The opening, as information: what the export and the import
      // start from.
      // As the app keeps it (D174: no journal), or with the journal kept
      // (`JOURNAL=1`, as before D174). Without it, the journal the
      // rebuild just posted is let go after the opening (`let go`: once,
      // as at the first opening of the version that keeps none).
      final source = bookSource(store, today, keepsJournal: keepsJournal);
      final before = sizeOf(file);
      final ledger = await timed('open', source.load);
      if (keepsJournal) {
        await source.journal.settled;
      } else {
        // Begun as the opening returned: its first moments are counted
        // in the opening's hold.
        await timed('let go', () => source.journalLetGo);
        expect(store.holdsJournal, isFalse);
        lines.add(
          '  file           ${before ~/ 1024} KiB before, '
          '${sizeOf(file) ~/ 1024} KiB once let go',
        );
      }
      expect(ledger.entries.length, count);

      // 匯出 全部: the entries taken here, the CSV written on a worker.
      final book = importBookOf(ledger);
      final csv = await timed('export', () {
        final entries = exportEntries(
          book,
          ExportSpan.all,
          today: today,
          from: today,
          to: today,
        );
        return writeApart(exportOf(book, entries));
      });
      expect(csv.length, greaterThan(count * 20));

      // 存一筆: one entry saved until it is kept, and, with the journal
      // kept, posted and checked against the figures (the median of 15).
      final account0 = ledger.accounts.all.first;
      final category0 = ledger.categories.forEntries(income: false).first;
      final saves = <int>[];
      for (var k = 0; k < 15; k++) {
        final watch = Stopwatch()..start();
        ledger.entryCommands.add(
          Entry(
            id: 'save$k',
            date: today,
            type: EntryType.expense,
            amount: 120 + k,
            account: account0.id,
            category: category0.name,
          ),
        );
        await ledger.settled;
        if (keepsJournal) await source.journal.settled;
        saves.add(watch.elapsedMicroseconds);
      }
      saves.sort();
      lines.add(
        '  save one       median ${saves[7]} µs, '
        'least ${saves.first} µs, most ${saves.last} µs',
      );

      // 匯入: as many lines more, read on a worker and found a slice at a
      // time (`import read`), then added to the book in one change
      // (`import add`), kept apart, and what follows a change that large
      // (`import kept`: the hold is the longest from then until 20 ms
      // after, so it can be longer than the step), and the journal
      // posted (`import posted`).
      final account = ledger.accounts.all.first.name;
      final category = ledger.categories.forEntries(income: false).first.name;
      final text = StringBuffer('日期,類型,金額,帳戶,轉入帳戶,分類,商家,備註,手續費\n');
      for (var i = 0; i < count; i++) {
        text.write(
          '2026-${1 + i % 9}-${1 + i % 28},支出,${1 + i % 900},$account,,'
          '$category,店${i % 30},匯入 $i,\n',
        );
      }
      final lines0 = text.toString();
      final found = await timed(
        'import read',
        () => importCsvApart(
          importBookOf(ledger),
          lines0,
          fallback: ledger.accounts.main,
          apart: readApart,
          due: sliceDue(),
        ),
      );
      await timed('import add', () async {
        addImport(ledger.entryCommands, found);
        await Future<void>.delayed(Duration.zero);
      });
      await timed('import kept', () async {
        await ledger.settled;
      });
      if (keepsJournal) {
        await timed('import posted', () async {
          await source.journal.settled;
        });
      }
      expect(ledger.entries.length, greaterThan(count));

      final load = File('/proc/loadavg').existsSync()
          ? File('/proc/loadavg').readAsStringSync().trim()
          : '?';
      // ignore: avoid_print
      print(
        [
          'BENCH 300k: $count entries, journal ${keepsJournal ? 'kept' : 'not kept'}, '
              '${Platform.numberOfProcessors} cores, '
              'load $load',
          ...lines,
        ].join('\n'),
      );
    },
  );
}
