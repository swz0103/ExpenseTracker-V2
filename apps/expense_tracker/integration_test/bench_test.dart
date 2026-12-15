import 'dart:io';

import 'package:expense_tracker/src/app/app.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_rebuild.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:storage/storage.dart' show EncryptedDatabase;
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

import '../test/support/held.dart';
import '../test/support/places.dart';

/// Times the app on an emulator in profile mode: writing and loading
/// three years of entries in the encrypted ledger, then switching tabs and
/// months, scrolling the records, opening the reports and saving one; the
/// memory the app holds then, and how long a backup of it takes. Run with
/// 3,600 entries (the figures kept since round 22), 10,000 (keys starting
/// `10k_`) and 100,000 (`100k_`). The emulator workflow prints them.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.reportData = {};

  testWidgets('three years of entries', (tester) async {
    await bench(binding, tester, count: 3600, key: (name) => name);
  });

  testWidgets('ten thousand entries', (tester) async {
    await bench(binding, tester, count: 10000, key: (name) => '10k_$name');
  });

  // Thirty years of a busy book: where memory and the backup are tested.
  testWidgets('a hundred thousand entries', (tester) async {
    await bench(binding, tester, count: 100000, key: (name) => '100k_$name');
  });
}

Future<void> bench(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester, {
  required int count,
  required String Function(String name) key,
}) async {
  final report = binding.reportData!;
  final directory = Directory.systemTemp.createTempSync('bench-');
  final vault = LedgerVault(
    directory,
    codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
  );
  final (open, _) = await vault.create('bench password');
  final dataSource = SqlLedgerDataSource(open.store);
  var ledger = await dataSource.load();
  final accounts = [
    for (final a in ledger.accounts.all)
      if (!a.kind.isDebt) a.id,
  ];
  final spending = [
    for (final c in ledger.categories.forEntries(income: false)) c.name,
  ];
  final earning = ledger.categories.forEntries(income: true).first.name;
  final today = ledger.today;
  final entries = [
    for (var i = 0; i < count; i++)
      Entry(
        id: ledger.newId(),
        date: today.subtract(Duration(days: (count - i) * 1095 ~/ count)),
        type: i % 30 == 0 ? EntryType.income : EntryType.expense,
        amount: i % 30 == 0 ? 52000 : 40 + i * 37 % 900,
        account: accounts[i % accounts.length],
        category: i % 30 == 0 ? earning : spending[i % spending.length],
        note: i.isEven ? '午餐' : '',
        tags: i % 7 == 0 ? const ['家用'] : const [],
      ),
  ];
  final writing = Stopwatch()..start();
  await dataSource.keep(WriteBatch(entries: entries));
  writing.stop();
  // The first opening after this version: every posting of the journal
  // made afresh from the records, on worker isolates, while the screen's
  // isolate only waits; the longest it was held then, in ms.
  final rebuilding = Stopwatch();
  final rebuilt = await timeHeld(() async {
    rebuilding.start();
    final posted = await open.store.postApart(
      postingWork(aside: const {}, start: const []),
      mark: (rules: journalRules, revision: open.store.revision),
    );
    rebuilding.stop();
    return posted;
  });
  expect(rebuilt.result.unposted, isEmpty, reason: 'every entry posted');
  report[key('journal_rebuild_ms')] = rebuilding.elapsedMilliseconds;
  report[key('journal_rebuild_held_ms')] = rebuilt.heldUs ~/ 1000;
  final loading = Stopwatch()..start();
  ledger = await dataSource.load();
  loading.stop();
  report[key('entries')] = count;
  report[key('write_ms')] = writing.elapsedMilliseconds;
  report[key('load_ms')] = loading.elapsedMilliseconds;
  // The memory the app holds with the book loaded, and the most it held
  // so far, in MiB.
  report[key('memory_mb')] = ProcessInfo.currentRss >> 20;
  report[key('memory_peak_mb')] = ProcessInfo.maxRss >> 20;
  // A backup of the whole book, as 設定 › 備份 makes one.
  final backingUp = Stopwatch()..start();
  await LedgerBackup.write(
    store: open.store,
    keys: open.keys,
    file: File('${directory.path}/bench.etbk'),
    backupId: 'bench',
    createdAt: DateTime.utc(2026, 10, 4),
  );
  backingUp.stop();
  report[key('backup_ms')] = backingUp.elapsedMilliseconds;
  report[key('backup_kb')] =
      File('${directory.path}/bench.etbk').lengthSync() >> 10;
  report[key('memory_peak_after_backup_mb')] = ProcessInfo.maxRss >> 20;

  await tester.pumpWidget(ExpenseApp(home: AppShell(ledger: ledger)));
  await tester.pumpAndSettle();
  Future<void> tap(String label) => go(tester, ['^$label']);

  Future<void> scroll() async {
    for (var i = 0; i < 4; i++) {
      await tester.fling(
        find.byType(Scrollable).first,
        const Offset(0, -600),
        2500,
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> tabs() async {
    for (final tab in ['紀錄', '帳戶', '更多', '總覽']) {
      await tap(tab);
    }
  }

  // Six months back on 總覽, each drawn in full.
  final months = Stopwatch();
  Future<void> monthsBack() async {
    months.start();
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byTooltip('上個月').first);
      await tester.pumpAndSettle();
    }
    months.stop();
  }

  await binding.watchPerformance(monthsBack, reportKey: key('months'));
  report[key('month_ms')] = months.elapsedMilliseconds ~/ 6;
  await binding.watchPerformance(tabs, reportKey: key('tabs'));
  await binding.watchPerformance(scroll, reportKey: key('overview_scroll'));
  await tap('紀錄');
  await binding.watchPerformance(scroll, reportKey: key('records_scroll'));
  await tap('更多');
  final opening = Stopwatch()..start();
  await tap('財務報表');
  opening.stop();
  report[key('reports_open_ms')] = opening.elapsedMilliseconds;
  await binding.watchPerformance(scroll, reportKey: key('reports'));

  // Entries saved while the records show: how long until the screen
  // shows the first (what the person waits for), and how long until the
  // store has it (in the background), in microseconds, since both can be
  // under a millisecond. The entries must really be there afterwards, or
  // the figures mean nothing.
  final before = ledger.entries.length;
  final shown = Stopwatch();
  final kept = Stopwatch();
  var saved = 0;
  Future<void> save() async {
    final first = saved++ == 0;
    if (first) {
      shown.start();
      kept.start();
    }
    ledger.entryCommands.add(entries.first.withId(ledger.newId()));
    await tester.pumpAndSettle();
    if (first) shown.stop();
    await ledger.settled;
    if (first) kept.stop();
  }

  await tap('紀錄');
  // The frame a save draws, over several saves, each in its own timeline
  // with the host witnessed around it: a save draws one frame, and that
  // one frame gave 5.5 ms on one run and 2.1 ms on another with the same
  // code (thresholds.md, "The save frame").
  report[key('save')] = await saveFrames(binding, save);
  expect(
    ledger.entries.length,
    before + saved,
    reason: 'the entries were not added',
  );
  expect(
    (await dataSource.load()).entries.length,
    before + saved,
    reason: 'the entries did not reach the store',
  );
  report[key('save_shown_us')] = shown.elapsedMicroseconds;
  report[key('save_kept_us')] = kept.elapsedMicroseconds;

  // The store's own share of a save, which the figures above hide behind
  // the screen's: 50 entries kept one at a time, each its own
  // transaction, timed on the thread that draws the screen. The median
  // and the slowest twentieth, in microseconds; a frame is 16,667.
  final each = <int>[];
  for (var i = 0; i < 50; i++) {
    final one = Stopwatch()..start();
    await dataSource.keep(
      WriteBatch(entries: [entries.first.withId(ledger.newId())]),
    );
    each.add(one.elapsedMicroseconds);
  }
  each.sort();
  report[key('keep_one_p50_us')] = each[25];
  report[key('keep_one_p95_us')] = each[47];
  report[key('keep_one_max_us')] = each.last;
  // Last: its two openings would weigh on the backup's time and the
  // memory read after it (review 142 LOW-6).
  await firstScreen(tester, open.store, report, key);
  open.close();
  directory.deleteSync(recursive: true);
}

/// The book opened as the app opens it (PRF-10), its journal kept, by a
/// build of the app: how long until the shell's first frame
/// (`first_screen_ms`), and until the journal's work after the opening is
/// done (`open_settled_ms`: the whole comparison, on this isolate in
/// slices). Then opened again as it was: the comparison kept, nothing is
/// compared (`reopen_compares`, review 138 R138-1), and how long until
/// the journal's work is done then (`reopen_settled_ms`).
Future<void> firstScreen(
  WidgetTester tester,
  EncryptedDatabase store,
  Map<String, dynamic> report,
  String Function(String name) key,
) async {
  Future<({int screen, int settled, int compares})> opening() async {
    final watch = Stopwatch()..start();
    var compares = 0;
    final source = SqlLedgerDataSource(store, keepsJournal: true);
    source.journal.compared
      ..build = 1
      ..onWhole = () => compares++;
    final book = await source.load();
    await tester.pumpWidget(ExpenseApp(home: AppShell(ledger: book)));
    final screen = watch.elapsedMilliseconds;
    await source.journal.settled;
    return (
      screen: screen,
      settled: watch.elapsedMilliseconds,
      compares: compares,
    );
  }

  final first = await opening();
  final again = await opening();
  report[key('first_screen_ms')] = first.screen;
  report[key('open_settled_ms')] = first.settled;
  report[key('open_compares')] = first.compares;
  report[key('reopen_settled_ms')] = again.settled;
  report[key('reopen_compares')] = again.compares;
}

/// How many saves the save frame is measured over first.
const saveRuns = 7;

/// The most saves taken when fewer than [ShareResult.leastClean] of the
/// first were clean (as `mediansOf` takes more on a busy host).
const saveMostRuns = 11;

/// The fields of a frame-timing summary that count over its frames:
/// summed over the saves, not their median taken.
const _summed = {
  'frame_count',
  'missed_frame_build_budget_count',
  'missed_frame_rasterizer_budget_count',
  'new_gen_gc_count',
  'old_gen_gc_count',
};

/// The save frame's figures: [save] run [saveRuns] times (up to
/// [saveMostRuns] on a busy host), each in its own `watchPerformance`
/// timeline between the two quiet windows `timeHeld` reads the host in
/// (test/support/held.dart; not `timeHeld` itself, whose 1 ms timer would
/// run on the isolate whose frame is measured). Each timing field is its
/// median over the saves the witness did not mark contended, or over all
/// of them when fewer than [ShareResult.leastClean] were clean
/// (`judged_on` says which), so a busy emulator still gives a figure to
/// gate, never a skip or a pass. The counts are summed, the frame lists
/// joined, and each save's build time and verdict kept in order
/// (`run_build_ms`, `run_contended`).
Future<Map<String, Object>> saveFrames(
  IntegrationTestWidgetsFlutterBinding binding,
  Future<void> Function() save,
) async {
  const scratch = '_save_frame';
  const build = 'average_frame_build_time_millis';
  final report = binding.reportData!;
  final host = HostWitness.ofThisHost;
  final summaries = <Map<String, dynamic>>[];
  final result = await mediansOf(
    first: saveRuns,
    most: saveMostRuns,
    // No limit here: tool/check_bench.dart gates the median.
    limits: const {},
    run: () async {
      final r0 = host.read();
      await Future<void>.delayed(quietWindow);
      final r1 = host.read();
      await binding.watchPerformance(save, reportKey: scratch);
      // The save's own work winds down before the window after, as in
      // `timeHeld`.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final r2 = host.read();
      await Future<void>.delayed(quietWindow);
      final r3 = host.read();
      final summary = report.remove(scratch) as Map<String, dynamic>;
      summaries.add(summary);
      return Held(
        {
          for (final MapEntry(:key, :value) in summary.entries)
            if (value is num) key: value.toDouble(),
        },
        0,
        Contention.around(
          before: host.between(r0, r1),
          during: host.between(r1, r2),
          after: host.between(r2, r3),
          whole: host.between(r0, r3),
        ),
      );
    },
  );
  final clean = result.cleanCount >= ShareResult.leastClean;
  final judged = clean ? result.clean : result.samples;
  double median(String field) {
    final values = [for (final s in judged) s.result[field]!]..sort();
    final n = values.length;
    return n.isOdd ? values[n ~/ 2] : (values[n ~/ 2 - 1] + values[n ~/ 2]) / 2;
  }

  final figures = <String, Object>{
    for (final MapEntry(:key, :value) in summaries.first.entries)
      if (_summed.contains(key))
        key: summaries.fold<num>(0, (sum, s) => sum + (s[key] as num))
      else if (value is num)
        key: median(key)
      else if (value is List)
        key: [for (final s in summaries) ...s[key] as List],
    'runs': result.taken,
    'clean_runs': result.cleanCount,
    'judged_on': clean ? 'clean' : 'all',
    'run_build_ms': [for (final s in result.samples) s.result[build]!],
    'run_contended': [for (final s in result.samples) s.contended],
  };
  // ignore: avoid_print
  print(
    [
      'save frame: build median ${figures[build]} ms over ${judged.length} '
          'of ${result.taken} saves (${result.cleanCount} clean)',
      for (final (i, s) in result.samples.indexed)
        '  save ${i + 1}: build ${s.result[build]} ms (${s.load})'
            '${s.contended ? ' CONTENDED' : ''}',
    ].join('\n'),
  );
  return figures;
}
