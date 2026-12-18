import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:storage/src/encrypted_database.dart'
    show connectionOf, readPagedWith, settlePagedOf, triggersOf;
import 'package:storage/src/paged_read.dart'
    show PagedHooks, PagedStep, pagedPlacesHeld;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// A paged read never starts, and a read done is never forgotten (its
/// place freed), inside a transaction of the store's own isolate (a
/// write's callback): a rollback would take the registration and the
/// triggers back with it, the read going on with nothing kept aside and
/// its place never freed, or bring back a row that names a place already
/// freed (review 157 R157-1). Both wait for the transaction to end.
void main() {
  late Directory dir;
  var n = 0;

  setUp(() => dir = Directory.systemTemp.createTempSync('paged-in-write-'));
  tearDown(() => dir.deleteSync(recursive: true));

  EncryptedDatabase withRows(int count) =>
      EncryptedDatabase.open(
        File('${dir.path}/l${n++}.db'),
        StorageKey.random(),
      )..write((w) {
        for (var i = 0; i < count; i++) {
          w.put('entry', 'e$i', 'v0');
        }
      });

  int registered(EncryptedDatabase store) =>
      connectionOf(store)
              .select('SELECT count(*) AS n FROM paged_read')
              .single['n']
          as int;

  test('a paged read asked for inside a write that rolls back starts once '
      'the write is done: of the book as kept then, under its revision, '
      'its place freed (review 157 R157-1, probe p22b)', () async {
    final store = withRows(50);
    final held = pagedPlacesHeld;
    late Future<String> read;
    expect(
      () => store.write((w) {
        w.put('entry', 'e1', 'ROLLED');
        read = store.readPaged(_revisionAndBodies, page: 5, tries: 1);
        throw StateError('roll back');
      }),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', 'roll back'),
      ),
    );
    // Written before the read starts: read, and its revision with it.
    store.write((w) {
      for (var i = 0; i < 50; i++) {
        w.put('entry', 'e$i', 'LATER');
      }
    });
    expect(
      await read,
      '${store.revision}: '
      '${[for (var i = 0; i < 50; i++) 'e$i=LATER'].join(',')}',
    );
    expect(triggersOf(store), isEmpty);
    expect(registered(store), 0);
    expect(pagedPlacesHeld, held);
    store.close();
  });

  test(
    'a paged read asked for inside a write that commits starts once the '
    'write is done, of the book with it (review 157 R157-1, probe p22a)',
    () async {
      final store = withRows(50);
      final held = pagedPlacesHeld;
      late Future<String> read;
      store.write((w) {
        w.put('entry', 'e1', 'v1');
        read = store.readPaged(_revisionAndBodies, page: 5, tries: 1);
        expect(triggersOf(store), isEmpty, reason: 'nothing made inside it');
        w.put('entry', 'e2', 'v1');
      });
      final kept = [
        for (var i = 0; i < 50; i++) 'e$i=${i == 1 || i == 2 ? 'v1' : 'v0'}',
      ].join(',');
      expect(await read, '${store.revision}: $kept');
      expect(triggersOf(store), isEmpty);
      expect(registered(store), 0);
      expect(pagedPlacesHeld, held);
      store.close();
    },
  );

  test('a paged read done whose settling is asked for inside a write is '
      'put off until the write is done, rolled back or not, and its place '
      'freed exactly once (review 157 R157-1)', () async {
    final store = withRows(30);
    final held = pagedPlacesHeld;
    final db = connectionOf(store);
    // The read's end is refused once, so it is still to be forgotten.
    db.execute(
      'CREATE TEMP TRIGGER hold_end BEFORE DELETE ON paged_read '
      "BEGIN SELECT RAISE(ABORT, 'held'); END",
    );
    expect(await store.readPaged(_bodies, page: 10), contains('e29=v0'));
    expect(settlePagedOf(store), 1);
    expect(pagedPlacesHeld, held + 1);
    db.execute('DROP TRIGGER temp.hold_end');

    // Asked for inside a write that rolls back: nothing freed there, so
    // nothing a rollback brings back names a place freed.
    var inside = <Object>[];
    expect(
      () => store.write((w) {
        w.put('entry', 'e1', 'x');
        inside = [settlePagedOf(store), pagedPlacesHeld, registered(store)];
        throw StateError('roll back');
      }),
      throwsStateError,
    );
    expect(inside, [1, held + 1, 1]);
    // Done once the write is: freed once, forgotten, triggers gone.
    expect(pagedPlacesHeld, held);
    expect(settlePagedOf(store), 0);
    expect(registered(store), 0);
    expect(triggersOf(store), isEmpty);

    // Nothing left to free again, by a write or a settling.
    store.write((w) => w.put('entry', 'e2', 'y'));
    expect(settlePagedOf(store), 0);
    expect(pagedPlacesHeld, held);
    expect(await store.readPaged(_bodies, page: 10), contains('e2=y'));
    expect(pagedPlacesHeld, held);
    store.close();
  });

  test('a work apart started just after a paged read is asked for, the '
      'store free: the read starts before it, never inside its '
      'transaction (half of it read new, half as it was)', () async {
    final store = withRows(10);
    final signs = Directory('${dir.path}/signs')..createSync();
    final revision = store.revision;
    final read = store.readPaged(_revisionAndBodies, page: 5, tries: 1);
    // In the same turn, as a save asked for at once does
    // (SqlLedgerDataSource._whenQuiet finds the store free).
    final work = store.workApart(_rewritesInHalves(signs.path));
    // Held here until the work's first half is written, its transaction
    // open: whatever the read does next, it does inside it.
    final begun = File('${signs.path}/begun');
    while (!begun.existsSync()) {
      sleep(const Duration(milliseconds: 1));
    }
    // The second half once what is queued on this isolate (the read's
    // start) is done.
    Timer.run(() => File('${signs.path}/go').createSync());
    await work;
    final old = [for (var i = 0; i < 10; i++) 'e$i=v0'].join(',');
    expect(await read, '$revision: $old');
    expect(store.revision, revision + 1);
    expect(triggersOf(store), isEmpty);
    expect(registered(store), 0);
    store.close();
  });

  test(
    'a store closed inside a write that rolls back still stops the '
    'paged read under way, once the write is done (review 157 R157-1)',
    () async {
      final store = withRows(30);
      final signs = Directory('${dir.path}/signs')..createSync();
      final at = ReceivePort();
      final reached = at.first;
      final read = readPagedWith(
        store,
        _bodies,
        page: 10,
        tries: 1,
        hooks: PagedHooks(steps: _waitsAtSecondPage(signs.path, at.sendPort)),
      );
      await reached;
      expect(
        () => store.write((w) {
          w.put('entry', 'e1', 'x');
          store.close();
          throw StateError('roll back');
        }),
        throwsStateError,
      );
      File('${signs.path}/go').createSync();
      // Stopped at its next page, the store closed: not read to the end.
      await expectLater(read, throwsStateError);
      expect(store.isOpen, isFalse);
    },
  );
}

/// The revision the read is of, and its records.
Future<String> _revisionAndBodies(PagedSnapshot s) async =>
    '${s.revision}: ${await _bodies(s)}';

/// The records as the pages give them.
Future<String> _bodies(PagedSnapshot s) async => [
  for (final p in s.pages)
    for (final r in p) '${r.id}=${r.body}',
].join(',');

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

/// Rewrites e0 to e9 in one transaction: the first half, then says so
/// (`begun` in [signs]) and waits for `go` there, then the second half.
Future<void> Function(ApartStore) _rewritesInHalves(String signs) =>
    (store) async => store.writeWith((w) {
      for (var i = 0; i < 5; i++) {
        w.put('entry', 'e$i', 'NEW');
      }
      File('$signs/begun').createSync();
      final go = File('$signs/go');
      final waited = Stopwatch()..start();
      while (!go.existsSync() && waited.elapsed.inSeconds < 10) {
        sleep(const Duration(milliseconds: 1));
      }
      for (var i = 5; i < 10; i++) {
        w.put('entry', 'e$i', 'NEW');
      }
    });
