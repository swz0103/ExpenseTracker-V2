import 'package:core/time/month_arithmetic.dart' show monthIndex;
import 'package:core/time/utc_days.dart' as days_of show dayOf;

/// A backup as the keeping rules see it: `revision`, the ledger's
/// revision it holds (null when its header could not be read), `at`,
/// when it was taken (the phone's clock, or Drive's), and `lineage`, the
/// history of the book it belongs to (`BackupHeader.lineage`): null for
/// one written before backups carried it, or unread.
typedef KeptBackup<T> = ({T item, int? revision, DateTime at, String? lineage});

/// Which of a place's backups stay (COR-06): the newest, then the newest
/// of each of the last [days] days, [weeks] weeks (Monday to Sunday) and
/// [months] calendar months that have one, as the background job keeps
/// them too (BackupPlan.kt, handed these numbers): a mistake found weeks
/// later still has a backup from before it.
///
/// The backups are kept by the history (lineage) of the book each holds
/// (WP4-B3). A book starts a new one when it is made, and each time a
/// backup is restored (on this phone or another): two backups of one
/// lineage are of one book changed on one phone, so the higher revision
/// is the newer whatever the phone's clock said (COR-02); the revisions
/// of two lineages say nothing of each other (review 122 #1, #4). So:
///
/// - each lineage keeps its newest, by revision: the state its book last
///   stood at, which a restore made by mistake, or the other phone of two
///   writing into one folder, may want back;
/// - the lineage of the book as it is now (`current`) and the one whose
///   newest backup is the latest of the others (the book before the last
///   restore, or another phone's) keep days, weeks and months of their
///   own ([fullLines]);
/// - the next ones keep their newest only, up to [mostLines] lineages;
///   older lineages, from more restores ago, are let go;
/// - those written before backups carried a lineage keep their newest by
///   time, and the days, weeks and months the book as it is now leaves
///   free: they make way as the book's own come;
/// - those whose header cannot be read keep their newest by time, and
///   days, weeks and months of their own.
///
/// However long the history, a place then holds at most about
/// 3 × 17 + [mostLines] backups, and mostly 17.
abstract final class BackupKeeping {
  static const days = 7;
  static const weeks = 4;
  static const months = 6;

  /// How many lineages keep days, weeks and months of their own.
  static const fullLines = 2;

  /// How many lineages keep at least their newest.
  static const mostLines = 8;

  /// Of [backups], those to let go: never the newest of a lineage among
  /// the [mostLines] latest, nor one [kept] says is to stay (the one just
  /// written). [current] is the lineage of the book as it is now; without
  /// it, that of the one [kept] keeps.
  static List<T> beyond<T>(
    List<KeptBackup<T>> backups, {
    String? current,
    bool Function(T item)? kept,
  }) {
    final stays = kept ?? (_) => false;
    final lines = <String, List<_Placed<T>>>{};
    final before = <_Placed<T>>[];
    final unread = <_Placed<T>>[];
    for (final (i, b) in backups.indexed) {
      final placed = _Placed(i, b);
      if (b.revision == null) {
        unread.add(placed);
      } else if (b.lineage case final lineage?) {
        (lines[lineage] ??= []).add(placed);
      } else {
        before.add(placed);
      }
    }
    final now =
        current ??
        [
          for (final b in backups)
            if (b.revision != null && stays(b.item)) b.lineage,
        ].nonNulls.firstOrNull;
    final gone = <T>[];
    final shared = _Buckets();
    for (final (rank, lineage) in _rankOf(lines, now).indexed) {
      final line = lines[lineage]!..sort(_byRevision);
      if (rank < fullLines) {
        _keep(line, lineage == now ? shared : _Buckets(), stays, gone);
      } else {
        for (final (j, b) in line.indexed) {
          if (!(stays(b.backup.item) || (j == 0 && rank < mostLines))) {
            gone.add(b.backup.item);
          }
        }
      }
    }
    _keep(
      before..sort(_byTime),
      lines.containsKey(now) ? shared : _Buckets(),
      stays,
      gone,
    );
    _keep(unread..sort(_byTime), _Buckets(), stays, gone);
    return gone;
  }

  /// The lineages of [lines] in the order they are kept in: [current]
  /// first, then by the time of their newest backup, the latest first
  /// (by name when two have the same).
  static List<String> _rankOf<T>(
    Map<String, List<_Placed<T>>> lines,
    String? current,
  ) {
    DateTime newest(String lineage) => lines[lineage]!
        .map((b) => b.backup.at)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    return lines.keys.toList()..sort((a, b) {
      if (a == current) return b == current ? 0 : -1;
      if (b == current) return 1;
      final byTime = newest(b).compareTo(newest(a));
      return byTime != 0 ? byTime : a.compareTo(b);
    });
  }

  /// Keeps of [group], newest first, the first, those [stays] keeps, and
  /// the newest of each day, week and month [buckets] still has room
  /// for; adds the others to [gone].
  static void _keep<T>(
    List<_Placed<T>> group,
    _Buckets buckets,
    bool Function(T item) stays,
    List<T> gone,
  ) {
    for (final (j, placed) in group.indexed) {
      final b = placed.backup;
      final d = dayOf(b.at);
      // Each taken in turn, whatever came before.
      final byDay = _take(buckets.day, d, days);
      final byWeek = _take(buckets.week, weekOf(d), weeks);
      final byMonth = _take(buckets.month, monthOf(b.at), months);
      if (!(j == 0 || stays(b.item) || byDay || byWeek || byMonth)) {
        gone.add(b.item);
      }
    }
  }

  /// Newest first by revision, then by time, then as handed.
  static int _byRevision<T>(_Placed<T> a, _Placed<T> b) {
    final byRevision = (b.backup.revision ?? 0).compareTo(
      a.backup.revision ?? 0,
    );
    return byRevision != 0 ? byRevision : _byTime(a, b);
  }

  /// Newest first by time, then as handed.
  static int _byTime<T>(_Placed<T> a, _Placed<T> b) {
    final byTime = b.backup.at.compareTo(a.backup.at);
    return byTime != 0 ? byTime : a.index.compareTo(b.index);
  }

  /// Takes [bucket] into [seen] when it is new there and fewer than
  /// [most] are: whether the backup stays for it.
  static bool _take(Set<int> seen, int bucket, int most) =>
      seen.length < most && seen.add(bucket);

  /// The day [at] falls on in the phone's time zone, counted from
  /// 1970-01-01.
  static int dayOf(DateTime at) =>
      days_of.dayOf(at.toLocal()).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  /// The week, Monday to Sunday, of the day [day] ([dayOf]): 1970-01-01
  /// was a Thursday.
  static int weekOf(int day) => ((day + 3) / 7).floor();

  /// The calendar month [at] falls in, in the phone's time zone.
  static int monthOf(DateTime at) {
    final local = at.toLocal();
    return monthIndex(local.year, local.month);
  }
}

/// A backup with its place in the list handed: two alike keep that order.
final class _Placed<T> {
  _Placed(this.index, this.backup);
  final int index;
  final KeptBackup<T> backup;
}

/// The days, weeks and months a group of backups has taken.
final class _Buckets {
  final day = <int>{};
  final week = <int>{};
  final month = <int>{};
}
