// Review 156 R156-1: what a large write of records costs, as a ratio to
// the same records written through a bare connection in the same process
// (each statement prepared afresh, no triggers): the same on a fast or a
// slow machine, unlike a time. The figures and how they were measured are
// in apps/expense_tracker/test/perf/thresholds.md ("Large writes beside
// the paged reads").
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show min;

import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:storage/src/encrypted_database.dart' show readPagedWith;
import 'package:storage/src/paged_read.dart' show PagedHooks, PagedStep;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// Records a measured write puts.
const _records = 20000;

/// The most a write of the store may cost, as a share of the bare one:
/// measured 0.18–0.36 with no read and after one, 1.25–1.44 beside one;
/// 4.5–12 before review 156 (every statement prepared afresh, the
/// triggers built into each). Whether the triggers are there with no
/// read is checked as a fact, not a time (`paged_read_triggers_test`).
const _limit = 3.0;

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('row-writes-'));
  tearDown(() => dir.deleteSync(recursive: true));

  test(
    'a large write costs about what a bare connection does: with no read, '
    'after one, and beside one (review 156 R156-1)',
    timeout: const Timeout(Duration(minutes: 4)),
    () async {
      final store = EncryptedDatabase.open(
        File('${dir.path}/l.db'),
        StorageKey.random(),
      );
      addTearDown(store.close);
      var round = 0;

      /// The quickest of five writes of [_records] by the store as a
      /// share of the quickest of five by the bare connection, the two
      /// taken in turn. Each quickest on its own: a moment the shared
      /// machine is busy slows whichever write it lands on, and the
      /// quickest of each is the one least slowed, so one busy moment no
      /// longer sets the share.
      Future<double> share(Future<int> Function(int round) write) async {
        var bare = 1 << 62;
        var kept = 1 << 62;
        for (var i = 0; i < 5; i++) {
          bare = min(bare, _bare());
          kept = min(kept, await write(round++));
        }
        return kept / bare;
      }

      Future<int> written(int round) async {
        final watch = Stopwatch()..start();
        store.write((w) {
          for (var i = 0; i < _records; i++) {
            w.put('entry', 'r$round-$i', '{"n":$i}');
          }
        });
        return watch.elapsedMicroseconds;
      }

      Future<Map<String, double>> measure() async {
        final cold = await share(written);
        await store.readPaged((s) async => s.pages.length);
        final after = await share(written);
        // Beside a read: one waits at its second page while it is written.
        final signs = Directory('${dir.path}/s${round++}')..createSync();
        final at = ReceivePort();
        final reached = at.first;
        final reading = readPagedWith(
          store,
          (s) async => s.pages.length,
          page: 10,
          tries: 1,
          hooks: PagedHooks(steps: _waitsAtSecondPage(signs.path, at.sendPort)),
        );
        await reached;
        final beside = await share(written);
        File('${signs.path}/go').createSync();
        await reading;
        return {
          'no read': cold,
          'after a read': after,
          'beside a read': beside,
        };
      }

      var figures = await measure();
      // ignore: avoid_print
      print('row writes, share of a bare connection: $figures');
      if (figures.values.any((f) => f >= _limit)) {
        // ignore: avoid_print
        print('row writes: OVER ITS LIMIT ONCE, measured again (TST-01)');
        figures = await measure();
        // ignore: avoid_print
        print('row writes, share of a bare connection: $figures');
      }
      for (final MapEntry(:key, :value) in figures.entries) {
        expect(value, lessThan(_limit), reason: key);
      }
    },
  );
}

/// [_records] records written through a bare connection in memory, each
/// statement prepared afresh, in one transaction: microseconds.
int _bare() {
  final db = sqlite3.openInMemory()
    ..execute(
      'CREATE TABLE rows (seq INTEGER PRIMARY KEY AUTOINCREMENT, '
      'shelf TEXT NOT NULL, id TEXT NOT NULL, body TEXT NOT NULL, '
      'UNIQUE (shelf, id)) STRICT',
    );
  try {
    final watch = Stopwatch()..start();
    db.execute('BEGIN IMMEDIATE');
    for (var i = 0; i < _records; i++) {
      db.execute(
        'INSERT INTO rows (shelf, id, body) VALUES (?, ?, ?) '
        'ON CONFLICT (shelf, id) DO UPDATE SET body = excluded.body',
        ['entry', 'r$i', '{"n":$i}'],
      );
    }
    db.execute('COMMIT');
    return watch.elapsedMicroseconds;
  } finally {
    db.close();
  }
}

/// Says it reached the second page, then waits there for `go` in [signs].
void Function(PagedStep) _waitsAtSecondPage(String signs, SendPort at) {
  var pages = 0;
  return (step) {
    if (step != PagedStep.page || ++pages != 2) return;
    at.send(null);
    while (!File('$signs/go').existsSync()) {
      sleep(const Duration(milliseconds: 2));
    }
  };
}
