import 'dart:math';

import 'package:storage/storage.dart';

/// The history (lineage) a book's backups belong to (WP4-B3): a random
/// number the book keeps beside its records, made anew when the book is
/// made and each time a backup is restored, on this phone or another.
/// Two backups of one lineage are of one book changed on one phone, so
/// the one of the higher revision is the newer; the revisions of two
/// lineages say nothing of each other (a restore of an older backup goes
/// on from its revision; a second phone counts on its own). The keeping
/// rules (the app's `BackupKeeping`) keep each lineage's newest.
///
/// A backup carries it at the end of its id (`BackupHeader.lineage`), so
/// the header keeps its keys and every version of the app reads it.
abstract final class BookLineage {
  /// The [EncryptedDatabase.meta] key it is kept under. Not carried by a
  /// backup: a book restored gets a new one.
  static const key = 'lineage';

  /// What comes between a backup's own id and its lineage.
  static const mark = '~';

  /// A new lineage: 48 random bits.
  static int fresh() {
    final random = Random.secure();
    return random.nextInt(1 << 24) * (1 << 24) + random.nextInt(1 << 24);
  }

  /// The lineage [store] keeps, as a backup carries it; null when none
  /// is kept (a book opened only by a version before them).
  static String? of(EncryptedDatabase store) =>
      store.meta(key)?.toRadixString(36);

  /// Gives [store] a lineage when it keeps none: a book made, or kept by
  /// a version before lineages, as its first backup is written. Not
  /// counted as a change.
  static void ensure(EncryptedDatabase store) {
    if (store.meta(key) != null) return;
    store.write((w) => w.setMeta(key, fresh()), counts: false);
  }

  /// The id a backup of [lineage] carries: its own [id] with the lineage
  /// after [mark].
  static String idWith(String id, String? lineage) =>
      lineage == null ? id : '$id$mark$lineage';

  /// The lineage the backup id [id] carries; null for one written before
  /// they were.
  static String? inId(String id) {
    final at = id.lastIndexOf(mark);
    if (at < 0) return null;
    final lineage = id.substring(at + 1);
    return _form.hasMatch(lineage) ? lineage : null;
  }

  static final _form = RegExp(r'^[0-9a-z]{1,12}$');
}
