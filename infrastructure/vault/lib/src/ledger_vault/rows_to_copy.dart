import 'package:storage/storage.dart';

/// Every record of [store] for a copy, once no write runs apart there,
/// and [store] frozen ([EncryptedDatabase.freeze]) in the same step as
/// they are read: from then on a write is refused rather than kept where
/// the copy no longer looks. Frozen here, not by the
/// caller once this returns: a caller resumes from an `await` of a
/// function that never waited only in a later microtask, after any
/// already queued, such as a save.
Future<List<StoredRow>> rowsToCopy(EncryptedDatabase store) async {
  while (true) {
    try {
      final rows = store.rows();
      store.freeze();
      return rows;
    } on StateError {
      if (!store.busyApart) rethrow;
      await store.idle;
    }
  }
}
