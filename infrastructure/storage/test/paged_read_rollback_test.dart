import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:storage/src/encrypted_database.dart' show readPagedWith;
import 'package:storage/src/paged_read.dart' show PagedHooks, PagedStep;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// A paged read (`EncryptedDatabase.readPaged`) beside writes rolled back,
/// and beside changes to what it has read already (review 151).
void main() {
  late Directory dir;
  var n = 0;

  setUp(() => dir = Directory.systemTemp.createTempSync('paged-rollback-'));
  tearDown(() => dir.deleteSync(recursive: true));

  EncryptedDatabase withRows(int count) =>
      EncryptedDatabase.open(
        File('${dir.path}/l${n++}.db'),
        StorageKey.random(),
      )..write((w) {
        for (var i = 0; i < count; i++) {
          w.put('entry', 'e$i', '{"n":$i}');
        }
      });

  test('a write apart rolled back between the records of a page and those '
      'kept aside is never read: the backup is the book as committed '
      '(review 151 R151-1)', () async {
    final store = withRows(10);
    final signs = Directory('${dir.path}/signs')..createSync();
    // The write apart changes e3 and waits; the read takes its page then
    // (its count of changes already holding that change), reads e3 as
    // written, and waits while the write rolls back.
    final reading = readPagedWith(
      store,
      _bodies,
      page: 10,
      tries: 1,
      hooks: PagedHooks(steps: _readsBetween(signs.path)),
    );
    await store.workApart(_rolledBackAfterRead(signs.path));
    expect(
      await reading,
      '1 10: ${[for (var i = 0; i < 10; i++) 'e$i {"n":$i}'].join(', ')}',
    );
    expect(store.revision, 1);
    expect(store.row('entry', 'e3')!.body, '{"n":3}');
    store.close();
  });

  test(
    'writes apart rolled back again and again while backups read, some '
    'kept beside them: each backup is the book as committed when it '
    'started',
    timeout: const Timeout(Duration(minutes: 3)),
    () async {
      final store = withRows(_stressed);
      var writing = true;
      var writes = 0;
      // Most fail and are rolled back, one in four is kept, with a
      // moment between them for a backup to start in.
      final writer = () async {
        while (writing) {
          final keep = ++writes % 4 == 0;
          await store.workApart(_rewrites(writes, keep: keep));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }();
      var beside = 0;
      for (var backup = 0; backup < 10; backup++) {
        await Future<void>.delayed(Duration.zero);
        if (store.busyApart) {
          backup--;
          await store.idle;
          continue;
        }
        // Nothing open beside it now: the read starts at this state.
        final committed =
            '${store.revision} ${store.count}: '
            '${store.rows().map((r) => '${r.id} ${r.body}').join(', ')}';
        final from = writes;
        expect(
          await readPagedWith(
            store,
            _bodies,
            tries: 1,
            hooks: const PagedHooks(steps: _dawdles),
          ),
          committed,
        );
        beside += writes - from;
      }
      writing = false;
      await writer;
      expect(beside, greaterThan(0), reason: 'written while they read');
      store.close();
    },
  );

  test('records changed in pages already read are neither kept aside nor '
      'counted against what it keeps: the read is not made again '
      '(review 151 R151-2)', () async {
    final store = withRows(6);
    final told = ReceivePort();
    var paused = 0;
    told.listen((go) {
      if (++paused == 1) {
        // e0..e3: the two pages read already, more than [aside].
        store.write((w) {
          for (var i = 0; i < 4; i++) {
            w.put('entry', 'e$i', '{"edited":true}');
          }
        });
        // e5, still to read: kept aside, read as it was.
        store.write((w) => w.put('entry', 'e5', '{"edited":true}'));
      }
      (go as SendPort).send(null);
    });
    try {
      final read = await store.readPaged(
        _bodiesPausingAfterSecond(told.sendPort),
        page: 2,
        aside: 3,
      );
      expect(paused, 1, reason: 'read once');
      expect(
        read,
        '1 6: ${[for (var i = 0; i < 6; i++) 'e$i {"n":$i}'].join(', ')}',
      );
    } finally {
      told.close();
    }
    expect(store.row('entry', 'e0')!.body, '{"edited":true}');
    store.close();
  });
}

/// How many records the stress test's book holds: a few pages of the
/// default, so a write rolled back may fall within a page's records.
const _stressed = 4000;

/// The facts and every record with its body, in order.
Future<String> _bodies(PagedSnapshot s) async =>
    '${s.revision} ${s.count}: '
    '${[for (final p in s.pages) ...p].map((r) => '${r.id} ${r.body}').join(', ')}';

/// [_bodies], the worker waiting on [to] after its second page.
Future<String> Function(PagedSnapshot) _bodiesPausingAfterSecond(SendPort to) =>
    (s) async {
      final rows = <String>[];
      var pages = 0;
      for (final page in s.pages) {
        rows.addAll(page.map((r) => '${r.id} ${r.body}'));
        if (++pages == 2) {
          final back = ReceivePort();
          to.send(back.sendPort);
          await back.first;
        }
      }
      return '${s.revision} ${s.count}: ${rows.join(', ')}';
    };

/// Signs between the two workers, as files: both wait in SQLite's calls,
/// with nothing to await.
bool _signed(String signs, String sign) => File('$signs/$sign').existsSync();

void _sign(String signs, String sign) =>
    File('$signs/$sign').createSync(recursive: true);

/// Waits for [sign], a second at most: a worker that never signs (the
/// read, waiting for the write to end) is not waited for longer.
void _waitFor(String signs, String sign) {
  final watch = Stopwatch()..start();
  while (!_signed(signs, sign) && watch.elapsed < const Duration(seconds: 1)) {
    sleep(const Duration(milliseconds: 1));
  }
}

/// The read's side: its first page taken once the write has changed e3;
/// its records read, it waits for the write to be rolled back.
void Function(PagedStep) _readsBetween(String signs) => (step) {
  if (_signed(signs, 'rolled back')) return;
  switch (step) {
    case PagedStep.page:
      _waitFor(signs, 'changed');
    case PagedStep.rows:
      _sign(signs, 'read');
      _waitFor(signs, 'rolled back');
    case PagedStep.state:
  }
};

/// The write's side: e3 changed, then given up (and rolled back) once
/// the read has read its page's records, or after a second.
Future<void> Function(ApartStore) _rolledBackAfterRead(String signs) =>
    (store) async {
      try {
        store.writeWith((w) {
          w.put('entry', 'e3', '{"BAD":1}');
          _sign(signs, 'changed');
          _waitFor(signs, 'read');
          throw StateError('given up');
        });
      } on StateError {
        // Rolled back: no revision ever held e3 so.
      }
      _sign(signs, 'rolled back');
    };

/// A page's records read, the read dawdles a moment before it reads
/// those kept aside: a write rolled back meanwhile falls in between more
/// often than by chance alone.
void _dawdles(PagedStep step) {
  if (step == PagedStep.rows) sleep(const Duration(milliseconds: 2));
}

/// Rewrites every record; given up and rolled back unless [keep], after
/// a moment's work.
Future<void> Function(ApartStore) _rewrites(int write, {required bool keep}) =>
    (store) async {
      try {
        store.writeWith((w) {
          for (var i = 0; i < _stressed; i++) {
            w.put('entry', 'e$i', '{"w":$write}');
          }
          sleep(Duration(microseconds: write * 3967 % 40000));
          if (!keep) throw StateError('given up');
        });
      } on StateError {
        // Rolled back.
      }
    };
