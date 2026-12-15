@Tags(['memory'])
library;

import 'dart:developer' show Service;
import 'dart:io';
import 'dart:isolate' as isolates show Isolate;

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

/// What a book of 100,000 entries keeps in memory once open, as the app
/// opens it (the journal kept and posted, the search's words worked out):
/// the heap the book adds after a full collection, read through the VM
/// service, which the same book gives to within a few MB on any run. RSS
/// is not gated: the same book opened twice differs by hundreds of MB,
/// as much as a collection has or has not run (thresholds.md, "What an
/// open book keeps", WP4-M1, PRF-04); it is printed, as information.
///
/// Needs the VM service: `MEMORY_GATE=1 flutter test --enable-vmservice
/// --tags memory test/perf/heap_gate_test.dart` (the host checks run it
/// so). Without MEMORY_GATE it is skipped; with it and no service, it
/// fails. `MEMORY_GATE_COUNT=300000` measures another size, not gated.
void main() {
  /// The most the open book may keep, in KB per 1,000 entries.
  const kbPerThousandLimit = 400;

  /// The most an entry with every field its default may take, in bytes.
  const plainEntryLimit = 96;

  final asked = Platform.environment['MEMORY_GATE'] != null;
  final count =
      int.tryParse(Platform.environment['MEMORY_GATE_COUNT'] ?? '') ?? 100000;
  final today = DateTime.utc(2026, 10, 4);

  test(
    'a book of 100,000 entries keeps what it did, no more',
    () async {
      final uri = (await Service.getInfo()).serverWebSocketUri;
      expect(uri, isNotNull, reason: 'run with --enable-vmservice');
      final vm = await vmServiceConnectUri(uri.toString());
      addTearDown(vm.dispose);
      final id = Service.getIsolateId(isolates.Isolate.current)!;
      final dir = Directory.systemTemp.createTempSync('heap-gate-');
      final file = File('${dir.path}/l.db');
      const key =
          'a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5'
          'a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5';
      // Written on an isolate of its own, gone when done: what the writing
      // made is not counted against the book read.
      await isolates.Isolate.run(() async {
        final store = EncryptedDatabase.open(file, StorageKey.fromHex(key));
        await _fill(_source(store, today), count, today);
        store.close();
      });
      final store = EncryptedDatabase.open(file, StorageKey.fromHex(key));
      addTearDown(() {
        store.close();
        dir.deleteSync(recursive: true);
      });

      final before = await _heap(vm, id);
      final kept = _source(store, today);
      final ledger = await kept.load();
      await kept.journal.settled;
      await ledger.entryQueryService.prepareSearch(() async => true);
      final rss = ProcessInfo.currentRss >> 20;
      final after = await _heap(vm, id);
      expect(ledger.entries.length, count);

      final kbPerThousand = (after.used - before.used) / 1024 / (count / 1000);
      final perEntry = after.entryBytes / after.entries;
      // ignore: avoid_print
      print(
        'HEAP ${count ~/ 1000}k: book ${kbPerThousand.toStringAsFixed(0)} KB '
        'per 1,000 entries (${(after.used - before.used) >> 20} MB), '
        'entry ${perEntry.toStringAsFixed(0)} B on average; heap '
        '${before.used >> 20} MB (${before.entries} entries) → ${after.used >> 20} MB; RSS after opening '
        '$rss MB (information only)',
      );
      if (count != 100000) return;
      expect(kbPerThousand, lessThanOrEqualTo(kbPerThousandLimit));
      expect(after.plainEntry, lessThanOrEqualTo(plainEntryLimit));
    },
    skip: asked ? false : 'MEMORY_GATE=1 and --enable-vmservice to run',
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

/// The book in [store], as the app opens it: the journal kept.
SqlLedgerDataSource _source(EncryptedDatabase store, DateTime today) =>
    SqlLedgerDataSource(
      store,
      clock: FixedClock(UtcInstant(today)),
      keepsJournal: true,
    );

/// [count] entries over five years, as a book of many years' bank
/// statements holds them: most a spending with a merchant, half with a
/// note of their own, a tag on every seventh; a transfer in ten, a
/// refund and an instalment purchase now and then.
Future<void> _fill(
  SqlLedgerDataSource source,
  int count,
  DateTime today,
) async {
  final first = await source.load();
  final accounts = [for (final a in first.accounts.all) a.id];
  final spending = [
    for (final c in first.categories.forEntries(income: false)) c.name,
  ];
  const chunk = 50000;
  for (var start = 0; start < count; start += chunk) {
    await source.keep(
      WriteBatch(
        entries: [
          for (var i = start; i < count && i < start + chunk; i++)
            Entry(
              id: 'e$i',
              date: today.subtract(Duration(days: (count - i) * 1825 ~/ count)),
              type: i % 10 == 0 ? EntryType.transfer : EntryType.expense,
              amount: 40 + i * 37 % 900,
              account: accounts[i % accounts.length],
              to: i % 10 == 0 ? accounts[(i + 1) % accounts.length] : null,
              category: spending[i % spending.length],
              note: i.isEven ? '刷卡 ${i * 7919 % 100003} 號' : '',
              merchant: '店${i * 31 % 300}',
              tags: i % 7 == 0 ? const ['家用'] : const [],
              installments: i % 97 == 0 ? 6 : 0,
            ),
        ],
      ),
    );
  }
}

/// The heap in use after a full collection, and what its entries take.
Future<({int used, int entries, int entryBytes, int plainEntry})> _heap(
  VmService vm,
  String isolate,
) async {
  final profile = await vm.getAllocationProfile(isolate, gc: true);
  final entry = profile.members!.where((m) => m.classRef?.name == 'Entry');
  final more = profile.members!.where((m) => m.classRef?.name == '_More');
  final entries = entry.firstOrNull?.instancesCurrent ?? 0;
  final entryBytes = entry.firstOrNull?.bytesCurrent ?? 0;
  return (
    used: profile.memoryUsage!.heapUsage!,
    entries: entries,
    entryBytes: entryBytes + (more.firstOrNull?.bytesCurrent ?? 0),
    plainEntry: entries == 0 ? 0 : entryBytes ~/ entries,
  );
}
