@Tags(['memory'])
library;

import 'dart:developer' show Service;
import 'dart:io';
import 'dart:isolate' as isolates show Isolate;

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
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
/// test/perf/heap_gate_test.dart` (the host checks run it so, this file
/// alone: `--tags memory` without a file loads every test file first).
/// Without MEMORY_GATE it is skipped; with it and no service, it fails.
/// `MEMORY_GATE_COUNT=300000` measures another size, not gated.
void main() {
  /// The most the open book may keep, in KB per 1,000 entries.
  const kbPerThousandLimit = 400;

  /// The most one `Entry` itself may take, in bytes: the same for every
  /// entry, its rarely set fields (`_More`) or not, as an object's size is
  /// its class's; so it holds `Entry` to its ten fields and the reference
  /// to its `_More`. That a plain entry makes no `_More` is held by
  /// [kbPerThousandLimit] and by the count of `_More` below.
  const entryShallowLimit = 96;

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
      final valid = await isolates.Isolate.run(() async {
        final store = EncryptedDatabase.open(file, StorageKey.fromHex(key));
        final valid = await _fill(_source(store, today), count, today);
        store.close();
        return valid;
      });
      expect(valid, isTrue, reason: 'the journal found the book written');
      final store = EncryptedDatabase.open(file, StorageKey.fromHex(key));
      addTearDown(() {
        store.close();
        dir.deleteSync(recursive: true);
      });

      final logged = ErrorLog.instance.entries.length;
      final before = await _heap(vm, id);
      final kept = _source(store, today);
      final ledger = await kept.load();
      // The journal compared with the book before the heap is read: what
      // the comparison made is gone, and it found the book in parity.
      await kept.journal.settled;
      await ledger.entryQueryService.prepareSearch(() async => true);
      final rss = ProcessInfo.currentRss >> 20;
      final after = await _heap(vm, id);
      expect(ledger.entries.length, count);
      expect(kept.journal.lastParity, isNot(isA<OutOfParity>()));
      expect(ErrorLog.instance.entries.length, logged);

      final kbPerThousand = (after.used - before.used) / 1024 / (count / 1000);
      final perEntry = after.entryBytes / after.entries;
      // ignore: avoid_print
      print(
        'HEAP ${count ~/ 1000}k: book ${kbPerThousand.toStringAsFixed(0)} KB '
        'per 1,000 entries (${(after.used - before.used) >> 20} MB), '
        'entry ${perEntry.toStringAsFixed(0)} B on average '
        '(${after.entryShallow} B each, ${after.more} with a _More); heap '
        '${before.used >> 20} MB (${before.entries} entries) → ${after.used >> 20} MB; RSS after opening '
        '$rss MB (information only)',
      );
      if (count != 100000) return;
      expect(kbPerThousand, lessThanOrEqualTo(kbPerThousandLimit));
      expect(after.entryShallow, lessThanOrEqualTo(entryShallowLimit));
      // Only the entries with a rarely set field keep a `_More`.
      final rare = [for (var i = 0; i < count; i++) i].where(_instalment);
      expect(after.more, lessThanOrEqualTo(rare.length));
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

/// Whether the [i]th entry is an instalment purchase: one in 97, never a
/// transfer, on the card ([_fill]).
bool _instalment(int i) => i % 97 == 0 && i % 10 != 0;

/// [count] entries over five years, as a book of many years' bank
/// statements holds them: most a spending with a merchant, half with a
/// note of their own, a tag on every seventh; a transfer in ten, and now
/// and then an instalment purchase on a credit card, the only account
/// one may be paid in instalments from (`InstallmentsOffCard`).
///
/// Added as an import adds them, the write rules checked, so the book
/// the journal is compared with holds them too: whether it was found in
/// parity, as the app finds a valid book.
Future<bool> _fill(
  SqlLedgerDataSource source,
  int count,
  DateTime today,
) async {
  final ledger = await source.load();
  final accounts = [for (final a in ledger.accounts.all) a.id];
  final spending = [
    for (final c in ledger.categories.forEntries(income: false)) c.name,
  ];
  const card = 'heap-card';
  ledger.entryCommands.addAll(
    [
      for (var i = 0; i < count; i++)
        Entry(
          id: 'e$i',
          date: today.subtract(Duration(days: (count - i) * 1825 ~/ count)),
          type: i % 10 == 0 ? EntryType.transfer : EntryType.expense,
          amount: 40 + i * 37 % 900,
          account: _instalment(i) ? card : accounts[i % accounts.length],
          to: i % 10 == 0 ? accounts[(i + 1) % accounts.length] : null,
          category: spending[i % spending.length],
          note: i.isEven ? '刷卡 ${i * 7919 % 100003} 號' : '',
          merchant: '店${i * 31 % 300}',
          tags: i % 7 == 0 ? const ['家用'] : const [],
          installments: _instalment(i) ? 6 : 0,
        ),
    ],
    accounts: [
      const Account(card, '卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
    ],
  );
  await ledger.settled;
  await source.journal.settled;
  return source.journal.lastParity is InParity;
}

/// The heap in use after a full collection, and what its entries take:
/// `Entry` and `_More` with their own fields (`entryShallow` is one
/// `Entry`'s size, the same for all), not what those fields point to.
Future<({int used, int entries, int entryBytes, int entryShallow, int more})>
_heap(VmService vm, String isolate) async {
  final profile = await vm.getAllocationProfile(isolate, gc: true);
  final entry = _ofEntries(profile, 'Entry');
  final more = _ofEntries(profile, '_More');
  final entries = entry?.instancesCurrent ?? 0;
  final entryBytes = entry?.bytesCurrent ?? 0;
  return (
    used: profile.memoryUsage!.heapUsage!,
    entries: entries,
    entryBytes: entryBytes + (more?.bytesCurrent ?? 0),
    entryShallow: entries == 0 ? 0 : entryBytes ~/ entries,
    more: more?.instancesCurrent ?? 0,
  );
}

/// The class [name] of `package:ledger_entries`, and no other of that name.
ClassHeapStats? _ofEntries(AllocationProfile profile, String name) => profile
    .members!
    .where(
      (m) =>
          m.classRef?.name == name &&
          (m.classRef?.library?.uri ?? '').startsWith(
            'package:ledger_entries/',
          ),
    )
    .firstOrNull;
