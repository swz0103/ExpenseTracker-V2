// Review 160 R160-1 (WP12-B): how long a save on the screen's isolate
// takes while a paged read (a backup) reads the book on its worker, for
// each page size asked, beside the same saves with no read. A bench, not
// a gate: times on a shared host. Run it with
//
//   BENCH=1 dart test test/paged_read_save_bench_test.dart
//
// (`PAGES=1000,500,250`, `ROUNDS=5`, `RECORDS=100000` by default;
// `DIR=/dev/shm` keeps the file in memory, the disk's own stalls left
// out: the host's disk is shared with other work). The
// page sizes take turns in each round, so the host's load falls on all
// of them alike. The figures and how they were read are in
// apps/expense_tracker/test/perf/thresholds.md ("Saves beside a backup's
// paged read").
import 'dart:convert';
import 'dart:io';

import 'package:storage/storage.dart';
import 'package:test/test.dart';

void main() {
  final env = Platform.environment;
  final asked = env['BENCH'] != null;
  final pages = [
    for (final p in (env['PAGES'] ?? '$pagedReadPage,500,250').split(','))
      int.parse(p.trim()),
  ];
  final rounds = int.parse(env['ROUNDS'] ?? '5');
  final records = int.parse(env['RECORDS'] ?? '100000');

  test(
    'a save beside a paged read, by page size',
    skip: asked ? false : 'BENCH=1 to run',
    timeout: const Timeout(Duration(minutes: 20)),
    () async {
      final dir = Directory(env['DIR'] ?? Directory.systemTemp.path)
          .createTempSync('paged-save-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = EncryptedDatabase.open(
        File('${dir.path}/l.db'),
        StorageKey.random(),
      );
      addTearDown(store.close);
      // About the size of an entry as the app keeps it (review 160 p3).
      final body = '{"amount":12345,"note":"${'x' * 180}"}';
      store.write((w) {
        for (var i = 0; i < records; i++) {
          w.put('entry', 'e$i', body);
        }
      });
      final beside = {for (final p in pages) p: <_Save>[]};
      final alone = <_Save>[];
      final reads = {for (final p in pages) p: <int>[]};
      final counts = {for (final p in pages) p: <int>[]};
      // How long every task waited on the disk (PSI `full`, ms) while
      // each page size's reads ran: a stall of the host's disk, not the
      // read's.
      final ioStall = {for (final p in pages) p: 0};
      // The same read with no save beside it: how long, and how far the
      // process's memory rose above where it was as the read began (MiB,
      // sampled each millisecond).
      final readsAlone = {for (final p in pages) p: <int>[]};
      final rises = {for (final p in pages) p: <int>[]};
      // Where in its read each round's slowest save came (ms from the
      // read's start).
      final slowestAt = {for (final p in pages) p: <String>[]};
      var n = 0;
      _Save save() {
        final before = _Sched.read();
        final watch = Stopwatch()..start();
        store.write((w) => w.put('entry', 'e${n++ % records}', body));
        watch.stop();
        return _Save(watch.elapsedMicroseconds, before, _Sched.read());
      }

      // Warm up: compiled before anything is timed.
      await store.readPaged(_backupLike, page: pages.first);
      for (var i = 0; i < 20; i++) {
        save();
      }
      for (var round = 0; round < rounds; round++) {
        for (final page in pages) {
          // Saves every 2 ms for as long as the read runs, as a person
          // saving while a backup is made would.
          final io = _ioFullUs();
          final watch = Stopwatch()..start();
          var done = false;
          final read = store
              .readPaged(_backupLike, page: page)
              .whenComplete(() => done = true);
          final mine = <_Save>[];
          final at = <int>[];
          while (!done) {
            at.add(watch.elapsedMilliseconds);
            mine.add(save());
            await Future<void>.delayed(const Duration(milliseconds: 2));
          }
          expect(await read, records);
          reads[page]!.add(watch.elapsedMilliseconds);
          ioStall[page] = ioStall[page]! + (_ioFullUs() - io) ~/ 1000;
          counts[page]!.add(mine.length);
          var worst = 0;
          for (var i = 1; i < mine.length; i++) {
            if (mine[i].wallUs > mine[worst].wallUs) worst = i;
          }
          if (mine.isNotEmpty) {
            slowestAt[page]!.add(
              '${mine[worst].wallUs ~/ 1000}ms@${at[worst]}',
            );
          }
          beside[page]!.addAll(mine);
          for (var i = 0; i < 50; i++) {
            alone.add(save());
            await Future<void>.delayed(const Duration(milliseconds: 2));
          }
          final base = ProcessInfo.currentRss;
          var top = base;
          final quiet = Stopwatch()..start();
          var over = false;
          final only = store
              .readPaged(_backupLike, page: page)
              .whenComplete(() => over = true);
          while (!over) {
            final rss = ProcessInfo.currentRss;
            if (rss > top) top = rss;
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }
          expect(await only, records);
          readsAlone[page]!.add(quiet.elapsedMilliseconds);
          rises[page]!.add((top - base) >> 20);
        }
      }
      final load = File('/proc/loadavg').existsSync()
          ? File('/proc/loadavg').readAsStringSync().trim()
          : '?';
      String figures(List<int> us) {
        final s = [...us]..sort();
        int at(double q) => s[((s.length - 1) * q).round()];
        return 'p50 ${at(.5)}, p95 ${at(.95)}, p99 ${at(.99)}, '
            'max ${s.last} µs';
      }

      String both(List<_Save> saves) => [
        'wall ${figures([for (final s in saves) s.wallUs])} '
            '(${saves.length} saves)',
        if (_Sched.here)
          '      less the waits for a core: '
              '${figures([for (final s in saves) s.lessRunqUs])}',
      ].join('\n');

      // ignore: avoid_print
      print(
        [
          'BENCH paged read beside saves: $records records, $rounds rounds, '
              'load $load',
          '  no read: ${both(alone)}',
          for (final page in pages) ...[
            '  page $page: ${both(beside[page]!)}',
            '    read ms by round ${reads[page]}; saves by round '
                '${counts[page]}; disk stalled ${ioStall[page]} ms in all',
            '    slowest save by round (ms@ms into the read) '
                '${slowestAt[page]}',
            '    read alone ms by round ${readsAlone[page]}; memory rose '
                '${rises[page]} MiB',
          ],
        ].join('\n'),
      );
    },
  );
}

/// The host's `/proc/pressure/io` `full` total (µs), or 0.
int _ioFullUs() {
  final file = File('/proc/pressure/io');
  if (!file.existsSync()) return 0;
  final full = file.readAsLinesSync().firstWhere(
    (l) => l.startsWith('full'),
    orElse: () => 'full total=0',
  );
  return int.parse(full.split('total=').last.trim());
}

/// One save: its wall time, and the thread's scheduler figures around it.
final class _Save {
  _Save(this.wallUs, this.before, this.after);

  final int wallUs;
  final _Sched? before;
  final _Sched? after;

  /// The wall time less the time the thread waited for a core
  /// (`schedstat`'s second field): what a host with a core to spare
  /// would have given, the waits on the connection's mutex and the disk
  /// kept.
  int get lessRunqUs => before == null || after == null
      ? wallUs
      : wallUs - (after!.runqNs - before!.runqNs) ~/ 1000;
}

/// The calling thread's `/proc/self/task/<tid>/schedstat` (Linux): the
/// time it ran and the time it waited for a core, in ns. The save runs on
/// one thread from start to end (it is synchronous), so the two readings
/// around it are of that thread. Null elsewhere.
final class _Sched {
  _Sched(this.runNs, this.runqNs);

  final int runNs;
  final int runqNs;

  static final bool here =
      Platform.isLinux && File('/proc/thread-self/schedstat').existsSync();

  static _Sched? read() {
    if (!here) return null;
    final f = File('/proc/thread-self/schedstat').readAsStringSync().split(' ');
    return _Sched(int.parse(f[0]), int.parse(f[1]));
  }
}

/// Each page made into JSON and gzipped on the worker, about what a
/// backup's sealing does with it (`LedgerBackup._sealRows`); how many
/// records were read.
Future<int> _backupLike(PagedSnapshot snapshot) async {
  var rows = 0;
  var bytes = 0;
  for (final page in snapshot.pages) {
    bytes += gzip
        .encode(
          utf8.encode(
            jsonEncode([
              for (final r in page) [r.shelf, r.id, r.body],
            ]),
          ),
        )
        .length;
    rows += page.length;
  }
  if (bytes == 0 && rows > 0) throw StateError('nothing sealed');
  return rows;
}
