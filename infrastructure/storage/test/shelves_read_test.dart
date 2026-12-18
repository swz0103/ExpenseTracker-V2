import 'dart:async';
import 'dart:io';

import 'package:storage/storage.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;
  late EncryptedDatabase store;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('shelves-read-');
    store = EncryptedDatabase.open(
      File('${directory.path}/book.db'),
      StorageKey.random(),
    );
  });

  tearDown(() {
    store.close();
    directory.deleteSync(recursive: true);
  });

  test('every record comes back on its shelf, in the order first kept', () {
    store.write((w) {
      for (var i = 0; i < 7; i++) {
        w.put(i.isEven ? 'entry' : 'account', '$i', '{"n":$i}');
      }
    });
    // Written over: it keeps its place (seq) among the entries.
    store.write((w) => w.put('entry', '0', '{"n":10}'));
    for (final page in [1, 2, 3, 7, 8, 100]) {
      final shelves = rowsByShelf(store, page: page);
      expect(shelves, completion(hasLength(2)), reason: 'page $page');
      expect(
        shelves.then((s) => [for (final r in s['entry']!) r.id]),
        completion(['0', '2', '4', '6']),
      );
      expect(
        shelves.then((s) => [for (final r in s['account']!) r.body]),
        completion(['{"n":1}', '{"n":3}', '{"n":5}']),
      );
      expect(
        shelves.then((s) => s['entry']!.first.body),
        completion('{"n":10}'),
      );
    }
  });

  test('an empty book is no shelves', () async {
    expect(await rowsByShelf(store, page: 5), isEmpty);
  });

  test('the event loop turns between pages, never within one', () async {
    store.write((w) {
      for (var i = 0; i < 10; i++) {
        w.put('entry', '$i', '{}');
      }
    });
    // A page of 4: pages of 4, 4 and 2, so two turns between them.
    var turns = 0;
    var reading = true;
    Future<void> count() async {
      while (reading) {
        await Future<void>.delayed(Duration.zero);
        if (reading) turns++;
      }
    }

    final counting = count();
    final shelves = await rowsByShelf(store, page: 4);
    reading = false;
    await counting;
    expect(shelves['entry'], hasLength(10));
    expect(turns, 2);
    // Pages of 5: a full last page is followed by an empty one, read
    // after a turn of its own, so again two.
    turns = 0;
    reading = true;
    final again = count();
    await rowsByShelf(store, page: 5);
    reading = false;
    await again;
    expect(turns, 2);
  });
}
