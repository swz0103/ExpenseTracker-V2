import 'encrypted_database.dart';

/// Every record kept in [store], by its shelf, each shelf's in the order
/// first kept: read [page] records at a time
/// ([EncryptedDatabase.rowsAfter]), a turn of the event loop between
/// pages, so the app draws the screen between them. Read at once, a book
/// of 100,000 entries held the screen still for a third of a second on a
/// computer, longer on a phone. [page] is the caller's (the app's
/// `readPage`), never one kept here (review 152 R152-5).
Future<Map<String, List<StoredRow>>> rowsByShelf(
  EncryptedDatabase store, {
  required int page,
}) async {
  final shelves = <String, List<StoredRow>>{};
  for (var after = 0; ;) {
    final rows = store.rowsAfter(after, limit: page);
    for (final row in rows) {
      (shelves[row.shelf] ??= []).add(row);
    }
    if (rows.length < page) break;
    after = rows.last.seq;
    await Future<void>.delayed(Duration.zero);
  }
  return shelves;
}
