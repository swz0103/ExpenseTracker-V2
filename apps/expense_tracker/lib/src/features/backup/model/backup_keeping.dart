import 'package:core/time/month_arithmetic.dart' show monthIndex;
import 'package:core/time/utc_days.dart' as days_of show dayOf;

/// A backup as the keeping rules see it: `revision`, the ledger's
/// revision it holds (null when its header could not be read), and `at`,
/// when it was taken (the phone's clock, or Drive's).
typedef KeptBackup<T> = ({T item, int? revision, DateTime at});

/// Which of a place's backups stay (COR-06): the newest, then the newest
/// of each of the last [days] days, [weeks] weeks (Monday to Sunday) and
/// [months] calendar months that have one, as the background job keeps
/// them too (BackupPlan.kt, handed these numbers): a mistake found weeks
/// later still has a backup from before it.
///
/// Which is newer is told by the revision each holds before the phone's
/// clock (COR-02): a clock set wrong once, a year on or ten years back,
/// never makes the backup just written look old and be let go, nor turns
/// the order of the others around. The time only sorts the days, weeks
/// and months.
///
/// The backups fall in three lines, each kept as above on its own: those
/// of the book as it is now (a revision up to `current`); those whose
/// revision cannot be read, by their time; and those of a revision past
/// the book's, left from before a restore of an older one (review 119).
/// So the newest of the book restored over, and of a week of its days,
/// stays however many backups the book restored has: a restore made by
/// mistake can still be undone from the place.
abstract final class BackupKeeping {
  static const days = 7;
  static const weeks = 4;
  static const months = 6;

  /// Of [backups], those to let go, oldest last: never the first of a
  /// line in the order above, nor one [kept] says is to stay (the one
  /// just written).
  static List<T> beyond<T>(
    List<KeptBackup<T>> backups, {
    required int current,
    bool Function(T item)? kept,
  }) {
    final lines = <int, ({Set<int> day, Set<int> week, Set<int> month})>{};
    final gone = <T>[];
    for (final b in inOrder(backups, current: current)) {
      final line = lineOf(b.revision, current);
      final first = !lines.containsKey(line);
      final seen = lines[line] ??= (day: {}, week: {}, month: {});
      final d = dayOf(b.at);
      var stays = first || (kept?.call(b.item) ?? false);
      stays |= _take(seen.day, d, days);
      stays |= _take(seen.week, weekOf(d), weeks);
      stays |= _take(seen.month, monthOf(b.at), months);
      if (!stays) gone.add(b.item);
    }
    return gone;
  }

  /// Takes [bucket] into [seen] when it is new there and fewer than
  /// [most] are: whether the backup stays for it.
  static bool _take(Set<int> seen, int bucket, int most) =>
      seen.length < most && seen.add(bucket);

  /// The line a backup of [revision] is kept in: 0 for the book as it is
  /// now ([current] or before), 1 for one unread, 2 for one from before
  /// a restore of an older book.
  static int lineOf(int? revision, int current) => switch (revision) {
    null => 1,
    final r when r > current => 2,
    _ => 0,
  };

  /// [backups] newest first, as [beyond] tells it: the book's own by
  /// revision, then those unread by their time, then those from before a
  /// restore by revision.
  static List<KeptBackup<T>> inOrder<T>(
    List<KeptBackup<T>> backups, {
    required int current,
  }) => [...backups]
    ..sort((a, b) {
      final byLine = lineOf(
        a.revision,
        current,
      ).compareTo(lineOf(b.revision, current));
      if (byLine != 0) return byLine;
      final byRevision = (b.revision ?? 0).compareTo(a.revision ?? 0);
      return byRevision != 0 ? byRevision : b.at.compareTo(a.at);
    });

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
