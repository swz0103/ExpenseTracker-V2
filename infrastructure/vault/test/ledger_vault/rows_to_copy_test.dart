// Review 160 R160-4: what a reset of the keys copies is read and the
// store frozen in one step. A save already queued in that turn (a write
// queue's `.then`, a wait for the store to be free going on) runs after
// both, never between them: it is refused, never kept where the copy no
// longer looks. Whether the read waited for a write apart or not.
import 'dart:async';
import 'dart:io';

import 'package:storage/storage.dart';
import 'package:test/test.dart';
import 'package:vault/src/ledger_vault/rows_to_copy.dart';

/// A work apart that holds the store until `go` is in [signs].
Future<void> Function(ApartStore) _holdUntil(String signs) => (store) async {
  final go = File('$signs/go');
  final waited = Stopwatch()..start();
  while (!go.existsSync() && waited.elapsed.inSeconds < 20) {
    sleep(const Duration(milliseconds: 1));
  }
};

void main() {
  late Directory directory;
  late EncryptedDatabase store;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('rows-to-copy-');
    store = EncryptedDatabase.open(
      File('${directory.path}/l.db'),
      StorageKey.random(),
    )..write((w) => w.put('entry', 'e1', '{}'));
  });
  tearDown(() {
    store.close();
    directory.deleteSync(recursive: true);
  });

  /// A save queued now, run in a later microtask of this turn: whether it
  /// was kept or refused.
  Future<bool> saveQueued() {
    final kept = Completer<bool>();
    scheduleMicrotask(() {
      try {
        store.write((w) => w.put('entry', 'late', '{}'));
        kept.complete(true);
      } on StateError {
        kept.complete(false);
      }
    });
    return kept.future;
  }

  test(
    'a save queued in the turn the store is read, free, is refused',
    () async {
      final saving = saveQueued();
      final rows = await rowsToCopy(store);
      final kept = await saving;
      expect(store.frozen, isTrue);
      expect([for (final r in rows) r.id].contains('late'), kept);
      expect(kept, isFalse, reason: 'never kept beside the copy');
    },
  );

  test('a save waiting beside the read for a write apart to end is kept '
      'in what is read, or refused', () async {
    final signs = Directory('${directory.path}/signs')..createSync();
    final held = store.workApart(_holdUntil(signs.path));
    final reading = rowsToCopy(store);
    final saving = store.idle.then((_) => saveQueued());
    File('${signs.path}/go').createSync();
    await held;
    final rows = await reading;
    final kept = await saving;
    expect([for (final r in rows) r.id].contains('late'), kept);
  });
}
