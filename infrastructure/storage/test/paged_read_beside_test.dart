import 'dart:async';
import 'dart:io';

import 'package:kernel/kernel.dart' show FreshPostingStore;
import 'package:storage/src/encrypted_database.dart' show readPagedWith;
import 'package:storage/src/paged_read.dart' show PagedHooks;
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// A paged read (`EncryptedDatabase.readPaged`) beside the other work on
/// its one connection: writes that read what the connection says of the
/// statement before, the journal posted afresh, a transaction left open
/// (review 153).
void main() {
  late Directory dir;
  var n = 0;

  setUp(() => dir = Directory.systemTemp.createTempSync('paged-beside-'));
  tearDown(() => dir.deleteSync(recursive: true));

  EncryptedDatabase withRows(int count, {String pad = ''}) =>
      EncryptedDatabase.open(
        File('${dir.path}/l${n++}.db'),
        StorageKey.random(),
      )..write((w) {
        for (var i = 0; i < count; i++) {
          w.put('entry', 'e$i', '{"n":$i$pad}');
        }
      });

  test(
    'a move that finds nothing to move puts the record as new while '
    'paged reads go on beside it: never lost (review 153 R153-1)',
    timeout: const Timeout(Duration(minutes: 2)),
    () async {
      final store = withRows(3000);
      var reading = true;
      var reads = 0;
      // A page at a time: a worker as busy beside the writes as it gets.
      final reader = () async {
        while (reading) {
          await store.readPaged(_count, page: 1, tries: 1);
          reads++;
        }
      }();
      var moves = 0;
      final lost = <String>[];
      final watch = Stopwatch()..start();
      while (watch.elapsed < const Duration(seconds: 12)) {
        for (var k = 0; k < 100; k++) {
          final id = 'm${moves++}';
          // Not in the trash: kept as new on `entry`.
          store.write((w) => w.move('trash', 'entry', id, '{}'));
          if (store.row('entry', id) == null) lost.add(id);
        }
        await Future<void>.delayed(Duration.zero);
      }
      reading = false;
      await reader;
      expect(reads, greaterThan(0));
      expect(lost, isEmpty, reason: '${lost.length} of $moves moves lost');
      store.close();
    },
  );

  test('the journal posted afresh while a backup reads a page waits for '
      'the page, never fails (review 153 R153-2)', () async {
    final store = withRows(3000, pad: ',"pad":"${'x' * 200}"');
    var posted = 0;
    final failed = <String>[];
    final watch = Stopwatch()..start();
    var backups = 0;
    while (watch.elapsed < const Duration(seconds: 6) || backups < 3) {
      var done = false;
      final reading = store.readPaged(_count, tries: 1);
      unawaited(reading.whenComplete(() => done = true));
      await Future<void>.delayed(const Duration(milliseconds: 2));
      while (!done) {
        try {
          await store.postApart(_nothing, mark: (rules: 1, revision: 1));
          posted++;
        } on SqliteException catch (error) {
          failed.add('${error.extendedResultCode}');
        }
      }
      expect(await reading, 3000);
      backups++;
    }
    expect(posted, greaterThan(0));
    expect(failed, isEmpty, reason: '${failed.length} of the posts failed');
    store.close();
  });

  test('a read waiting for a transaction left open stops when the store '
      'closes (review 153 R153-3)', () async {
    final store = withRows(5);
    // The journal posted afresh on this isolate holds its transaction
    // open until it is finished: never here.
    store.journal.begin();
    final reading = store.readPaged(_count, page: 2);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    store.close();
    await expectLater(
      reading.timeout(const Duration(seconds: 10)),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('closed'),
        ),
      ),
    );
    expect(store.isOpen, isFalse);
  });

  test('the pages are gone through once: a second time is refused, never '
      'read as the book is now (review 153 R153-7)', () async {
    final store = withRows(5);
    expect(await store.readPaged(_twice, page: 2), 'refused after 5');
    store.close();
  });

  test('what a paged read waits for beside it has a limit: a transaction '
      'never ended fails the read (review 153 R153-3)', () async {
    final store = withRows(5);
    store.journal.begin();
    await expectLater(
      readPagedWith(
        store,
        _count,
        page: 2,
        hooks: const PagedHooks(openWaitMost: Duration(milliseconds: 300)),
      ).timeout(const Duration(seconds: 10)),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', contains('open')),
      ),
    );
    store.close();
  });

  group('the connection is shared by threads (review 153 R153-1)', () {
    final lib = Directory('lib');
    String source(String name) => File('${lib.path}/$name').readAsStringSync();

    test('nothing reads what the connection says of the statement before '
        '(changes(), the row last put): another thread may have run one '
        'since', () {
      final reads = RegExp(
        r'updatedRows|lastInsertRowId|(?<!total_)changes\(\)|'
        r'last_insert_rowid',
      );
      final found = [
        for (final file in lib.listSync(recursive: true).whereType<File>())
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (!line.trimLeft().startsWith('//') && reads.hasMatch(line))
              '${file.path}:${i + 1}: $line',
      ];
      expect(found, isEmpty);
    });

    test("a paged read's worker only reads: it changes nothing on the "
        'connection', () {
      final worker = source('src/paged_read.dart')
          .split('final class _PagedReader')[1];
      expect(worker, isNot(contains('.execute(')));
    });

    test('the seams tests set a paged read going with are not exported', () {
      final exports = source('storage.dart');
      for (final seam in ['PagedStep', 'PagedHooks', 'readPagedWith']) {
        expect(
          RegExp('show[^;]*\\b$seam\\b').hasMatch(exports),
          isFalse,
          reason: seam,
        );
      }
      expect(exports, contains('hide readPagedWith'));
    });
  });
}

/// How many records there are, as the pages give them.
Future<int> _count(PagedSnapshot s) async {
  var n = 0;
  for (final p in s.pages) {
    n += p.length;
  }
  return n;
}

/// The pages gone through, then once more.
Future<String> _twice(PagedSnapshot s) async {
  final first = s.pages.expand((p) => p).length;
  try {
    final again = s.pages.expand((p) => p).length;
    return 'read again: $first then $again';
  } on StateError {
    return 'refused after $first';
  }
}

/// A journal posted afresh with nothing in it.
Future<PostedApart<int>> _nothing(
  ReadKept rows,
  void Function(FreshPostingStore part) add,
) async {
  add(FreshPostingStore());
  return (result: 0, accounts: const <Never>[]);
}
