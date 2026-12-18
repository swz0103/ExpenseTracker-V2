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
/// of two lineages say nothing of each other (review 122 #1, #4), and
/// neither do their times, each from its own phone's clock (review 130
/// #3). So each lineage is kept on its own, alike whichever phone prunes
/// the place (two phones writing into one folder keep each other's
/// alike, review 130 #3):
///
/// - its newest, by revision: the state its book last stood at, which a
///   restore made by mistake, or the other phone of two writing into one
///   folder, may want back. No lineage is ever let go whole, however
///   many there are or however old;
/// - and the newest of each of its own last days, weeks and months.
///
/// Those that cannot be told apart by lineage are never let go here
/// (review 130 #4, #6): those written by a version before backups carried
/// one (that version kept them by its own rules, and no more come once
/// it is brought up), and those whose header cannot be read (a file not
/// yet synced down, a folder offline): a backup unread this time is
/// never what makes one go.
///
/// A place so holds at most about 17 backups for each lineage, mostly
/// one or two lineages: one more each time a backup is restored.
///
/// The app's own backups, in its private folder, are the one exception
/// to keeping every lineage ([ownLineages]): only this phone writes
/// there, and they can be removed no other way than by uninstalling.
abstract final class BackupKeeping {
  static const days = 7;
  static const weeks = 4;
  static const months = 6;

  /// How many lineages the app's own backups keep: the book's own and the
  /// two before the last two restores, as many as the ledgers kept before
  /// a restore from settings (two, `restoreAnother`), so a restore that
  /// can be gone back on from the lock screen has its history here too.
  /// Older lineages are let go whole: else each restore would add about
  /// 17 backups for good, which only uninstalling removes.
  static const ownLineages = 3;

  /// Of [backups], those to let go: never the newest of a lineage, nor
  /// one [kept] says is to stay (the one just written), nor one without
  /// a lineage or unread.
  ///
  /// With [lineages], only that many lineages stay, the others let go
  /// whole: first the lineage of one [kept] keeps, then those whose
  /// newest backup was taken last. For a place one phone alone writes
  /// ([ownLineages]); a shared one keeps every lineage.
  static List<T> beyond<T>(
    List<KeptBackup<T>> backups, {
    bool Function(T item)? kept,
    int? lineages,
  }) {
    final stays = kept ?? (_) => false;
    final lines = <String, List<_Placed<T>>>{};
    for (final (i, b) in backups.indexed) {
      if (b.lineage case final lineage? when b.revision != null) {
        (lines[lineage] ??= []).add(_Placed(i, b));
      }
    }
    final gone = <T>[];
    final names = lines.keys.toList()..sort();
    if (lineages != null && names.length > lineages) {
      final ranked = [...names]
        ..sort((a, b) => _byLast(lines[a]!, lines[b]!, stays));
      for (final lineage in ranked.skip(lineages)) {
        // A lineage that holds one to stay is never let go.
        if (lines[lineage]!.any((p) => stays(p.backup.item))) continue;
        names.remove(lineage);
        gone.addAll([for (final p in lines[lineage]!) p.backup.item]);
      }
    }
    for (final lineage in names) {
      _keep(lines[lineage]!..sort(_byRevision), _Buckets(), stays, gone);
    }
    return gone;
  }

  /// Orders two lineages for [beyond]'s `lineages`: the one holding a
  /// backup [stays] keeps first, then the one whose newest backup was
  /// taken last.
  static int _byLast<T>(
    List<_Placed<T>> a,
    List<_Placed<T>> b,
    bool Function(T item) stays,
  ) {
    bool held(List<_Placed<T>> line) => line.any((p) => stays(p.backup.item));
    if (held(a) != held(b)) return held(a) ? -1 : 1;
    DateTime last(List<_Placed<T>> line) =>
        line.map((p) => p.backup.at).reduce((x, y) => x.isAfter(y) ? x : y);
    return last(b).compareTo(last(a));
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
    final byRevision = b.backup.revision!.compareTo(a.backup.revision!);
    if (byRevision != 0) return byRevision;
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
