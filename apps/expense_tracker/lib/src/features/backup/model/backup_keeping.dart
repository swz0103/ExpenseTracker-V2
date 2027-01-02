import 'dart:math';

/// A backup as the keeping rules see it: `revision`, the ledger's
/// revision it holds (null when its header could not be read), `at`,
/// when it was taken (the phone's clock, or Drive's), and `lineage`, the
/// history of the book it belongs to (`BackupHeader.lineage`): null for
/// one written before backups carried it, or unread.
typedef KeptBackup<T> = ({T item, int? revision, DateTime at, String? lineage});

/// Which of a book's backups stay in a place: [most] in all, as the
/// background job keeps them too (BackupPlan.kt, handed these numbers).
///
/// A book starts a new history (lineage) when it is made, and each time a
/// backup is restored, on this phone or another: two backups of one
/// lineage are of one book changed on one phone, so the higher revision
/// is the newer whatever the phone's clock said; the revisions of two
/// lineages say nothing of each other. So, once a backup was written, the
/// [most] are taken in this order:
///
/// - the one just written;
/// - the newest of each other lineage, of [others] at most, those taken
///   last first: the book as it last stood before a restore, or on
///   another phone writing into the same place;
/// - the next newest of the written one's own lineage, which so keeps
///   `most - others` at least: a mistake in the last has one before it;
/// - what else the other lineages have, so a place just restored from
///   still holds [most];
/// - those written by a version before backups carried a lineage, which
///   are older than any that does, the last taken first: they stay until
///   there are [most] that do.
///
/// Backups of one revision of a lineage hold the same book: all but the
/// one written last are taken only when nothing else is left, so a backup
/// made by hand over and over does not push out the book's earlier days.
///
/// Those whose header cannot be read (a file not yet synced down, a
/// folder offline) are never let go here and do not count.
abstract final class BackupKeeping {
  /// How many of a book's backups stay in each place.
  static const most = 5;

  /// How many of them at most are another lineage's newest while the
  /// book's own has more to keep.
  static const others = 3;

  /// Of [backups], a place's of one book, those to let go once the one
  /// [written] was written. None while that one is not among them, or its
  /// lineage cannot be told: what is there is then not known well enough.
  static List<T> beyond<T>(
    List<KeptBackup<T>> backups, {
    required bool Function(T item) written,
  }) {
    final lines = <String, List<_Placed<T>>>{};
    final before = <_Placed<T>>[];
    for (final (i, b) in backups.indexed) {
      if (b.revision == null) continue;
      if (b.lineage case final lineage?) {
        (lines[lineage] ??= []).add(_Placed(i, lineage, b));
      } else {
        before.add(_Placed(i, '', b));
      }
    }
    final made = lines.values
        .expand((line) => line)
        .where((p) => written(p.backup.item))
        .firstOrNull;
    if (made == null) return [];
    final own = <_Placed<T>>[], other = <_Placed<T>>[], again = <_Placed<T>>[];
    for (final MapEntry(key: lineage, value: line) in lines.entries) {
      final mine = lineage == made.lineage;
      final seen = {if (mine) made.revision};
      for (final p in line..sort(_byRevision)) {
        if (identical(p, made)) continue;
        if (!seen.add(p.revision)) {
          again.add(p);
        } else {
          (mine ? own : other).add(p..depth = seen.length);
        }
      }
    }
    other.sort(
      (a, b) => a.depth != b.depth ? a.depth - b.depth : _byLast(a, b),
    );
    final first = min(others, other.where((p) => p.depth == 1).length);
    return [
      for (final p in [
        made,
        ...other.take(first),
        ...own,
        ...other.skip(first),
        ...before..sort(_byLast),
        ...again..sort(_byLast),
      ].skip(most))
        p.backup.item,
    ];
  }

  /// Newest first by revision, then by time, then as handed: of one
  /// lineage.
  static int _byRevision<T>(_Placed<T> a, _Placed<T> b) =>
      a.revision != b.revision
      ? b.revision.compareTo(a.revision)
      : _byLast(a, b);

  /// The one taken last first, then by lineage, then as handed.
  static int _byLast<T>(_Placed<T> a, _Placed<T> b) {
    final byTime = b.backup.at.compareTo(a.backup.at);
    if (byTime != 0) return byTime;
    final byLineage = a.lineage.compareTo(b.lineage);
    return byLineage != 0 ? byLineage : a.index - b.index;
  }
}

/// A backup told apart by [lineage], with its place in the list handed:
/// two alike keep that order.
final class _Placed<T> {
  _Placed(this.index, this.lineage, this.backup);
  final int index;
  final String lineage;
  final KeptBackup<T> backup;

  int get revision => backup.revision!;

  /// Which of its lineage's revisions it is, the newest 1; among the
  /// other lineages', the newest of each come first by it.
  var depth = 0;
}
