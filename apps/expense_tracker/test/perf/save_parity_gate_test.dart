/// The journal's check after a save compares what the save touched (WP4-F,
/// PRF-01): its accounts from its day on, its months, not every day of
/// every account. The save gate (save_scale_gate_test.dart) leaves the
/// check out (`compares: false`); this one times a save of last week with
/// its check, settled, on a 100,000-entry book in the app's store, as a
/// share of the whole check of the same book at once (what every save
/// cost before), so it holds on any machine: under `save_check_share`
/// (journal_thresholds.json). A ratio of two books' sizes would not see
/// it: the whole check grows with the days the book spans, not with its
/// entries. Judged on the runs the host did not stall (held.dart,
/// `mediansOf`).
@Tags(['timing'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

import '../core/ledger/journal/posted_book.dart' show figuresOf;
import '../support/held.dart';
import '../support/timing_gate.dart';

void main() {
  final today = DateTime.utc(2026, 10, 4);

  Ledger book(int count) {
    final r = Random(1);
    return Ledger(
      today: today,
      accounts: [
        for (var i = 0; i < 3; i++)
          Account('a$i', '帳戶$i', AccountKind.bank, 100000),
      ],
      categories: const [],
      entries: [
        for (var i = 0; i < count; i++)
          Entry(
            id: 'e$i',
            date: today.subtract(Duration(days: r.nextInt(365 * 5))),
            type: r.nextInt(8) == 0 ? EntryType.income : EntryType.expense,
            amount: 30 + r.nextInt(2000),
            account: 'a${r.nextInt(3)}',
            category: '飲食',
          ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
  }

  /// The book's journal in the app's store (its indexes read a span of
  /// days, as the check after a save does; the memory store reads every
  /// posting of the account), checked against the book as the app keeps
  /// it: after opening, and after every save.
  Future<JournalKeeper> journalOf(Ledger ledger) async {
    final directory = Directory.systemTemp.createTempSync('save-check-');
    final store = EncryptedDatabase.open(
      File('${directory.path}/ledger.db'),
      StorageKey.random(),
    );
    addTearDown(() {
      store.close();
      directory.deleteSync(recursive: true);
    });
    final keeper = JournalKeeper(
      store: store.journal,
      revision: () => ledger.revision,
      entrySeqs: () => {
        for (final (i, e) in ledger.entries.all.indexed) e.id: i + 1,
      },
      recordOf: (id) => switch (ledger.entries.byId(id)) {
        final e? => (entry: e, seq: ledger.entries.orderOf(id) + 1),
        null => null,
      },
      isOpen: () => store.isOpen,
    );
    keeper.open(ledger);
    await keeper.settled;
    expect(keeper.lastParity, isA<InParity>());
    return keeper;
  }

  var saved = 0;

  /// The median time, in µs, of saving one entry of last week on
  /// [ledger] and the check after it, settled.
  Future<int> saveChecked(Ledger ledger, JournalKeeper journal) async {
    final times = <int>[];
    for (var k = 0; k < 7; k++) {
      final entry = Entry(
        id: 'new${saved++}',
        date: today.subtract(Duration(days: k)),
        type: EntryType.expense,
        amount: 120,
        account: 'a${k % 3}',
        category: '飲食',
      );
      final watch = Stopwatch()..start();
      ledger.entryCommands.add(entry);
      journal.kept(WriteBatch(entries: [entry]));
      await journal.settled;
      times.add(watch.elapsedMicroseconds);
      expect(journal.lastParity, isA<InParity>());
    }
    times.sort();
    return times[times.length ~/ 2];
  }

  /// The time, in µs, of the whole check of [ledger] at once, as after
  /// opening: what every save cost before PRF-01.
  Future<int> wholeCheck(Ledger ledger, JournalKeeper journal) async {
    final watch = Stopwatch()..start();
    final parity = await checkParity(
      today: figuresOf(ledger),
      reader: journal.reader,
    );
    final us = watch.elapsedMicroseconds;
    expect(parity, isA<InParity>());
    return us;
  }

  test('the check after a save is a small share of the whole check', () async {
    final limits = jsonDecode(
      File('test/perf/journal_thresholds.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final limit = (limits['save_check_share']! as num).toDouble();
    final ledger = book(100000);
    final journal = await journalOf(ledger);
    // The first save and check work out once what the screens read anyway.
    await saveChecked(ledger, journal);
    await wholeCheck(ledger, journal);
    // Each save's parity is checked as it is measured, and a break fails
    // at once: only the timing is measured again (R136-3).
    await timingGate(
      'save_check',
      () => mediansOf(
        run: () => timeHeld(() async {
          final saved = await saveChecked(ledger, journal);
          final whole = await wholeCheck(ledger, journal);
          // ignore: avoid_print
          print('save_check: a save and its check $saved µs, whole $whole µs');
          return {'save_check': saved / whole};
        }),
        limits: {'save_check': limit},
      ),
    );
  }, timeout: const Timeout(Duration(minutes: 15)));
}
