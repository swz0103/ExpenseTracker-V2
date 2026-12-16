import 'dart:io';

import 'package:kernel/kernel.dart';
import 'package:storage/storage.dart';
import 'package:test/test.dart';

/// The last whole comparison found the same (review 138 R138-1): kept in
/// the file beside the mark, and let go with it.
void main() {
  late Directory directory;
  late File file;
  late StorageKey key;
  late EncryptedDatabase store;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('journal-checked-');
    file = File('${directory.path}/ledger.db');
    key = StorageKey.random();
    store = EncryptedDatabase.open(file, key);
  });

  tearDown(() {
    store.close();
    directory.deleteSync(recursive: true);
  });

  const check = (rules: 5, revision: 3, build: 10042, day: 20261004);

  test('a comparison kept is read back after the file is opened again', () {
    expect(store.journal.checked, isNull);
    store.journal.transaction(() {
      store.journal.keepMark((rules: 5, revision: 3));
      store.journal.keepChecked(check);
    });
    store.close();
    store = EncryptedDatabase.open(file, key);
    expect(store.journal.checked, check);
    expect(store.journal.mark, (rules: 5, revision: 3));
  });

  test('a mark kept, forgotten or the journal cleared lets the comparison '
      'go', () {
    void compared() => store.journal.transaction(() {
      store.journal.keepMark((rules: 5, revision: 3));
      store.journal.keepChecked(check);
    });

    compared();
    store.journal.transaction(
      () => store.journal.keepMark((rules: 5, revision: 4)),
    );
    expect(store.journal.checked, isNull, reason: 'a new mark');

    compared();
    store.journal.transaction(
      () => store.journal.keepMark((rules: 5, revision: 3)),
    );
    expect(store.journal.checked, isNull, reason: 'the same mark again');

    compared();
    store.write((_) => store.journal.forgetMark(), counts: false);
    expect(store.journal.checked, isNull, reason: 'the mark forgotten');

    compared();
    store.journal.transaction(store.journal.clear);
    expect(store.journal.checked, isNull, reason: 'the journal cleared');
  });

  test('a comparison kept in a transaction let go is not kept', () {
    expect(
      () => store.journal.transaction(() {
        store.journal.keepChecked(check);
        throw StateError('let go');
      }),
      throwsStateError,
    );
    expect(store.journal.checked, isNull);
  });

  test('the in-memory store keeps and lets go of it the same way', () {
    final memory = MemoryPostingStore();
    memory.transaction(() {
      memory.keepMark((rules: 5, revision: 3));
      memory.keepChecked(check);
    });
    expect(memory.checked, check);
    expect(
      () => memory.transaction(() {
        memory.keepMark((rules: 5, revision: 4));
        throw StateError('let go');
      }),
      throwsStateError,
    );
    expect(memory.checked, check, reason: 'undone with the mark');
    memory.transaction(() => memory.keepMark((rules: 5, revision: 4)));
    expect(memory.checked, isNull);
  });
}
