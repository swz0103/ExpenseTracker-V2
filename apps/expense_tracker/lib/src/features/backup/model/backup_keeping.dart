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
/// the order of the others around. Backups of a revision past the book's
/// (`current`), left from before a restore of an older one, come after
/// those of the book as it is now; those whose revision cannot be read,
/// between the two, by their time. The time only sorts the days, weeks
/// and months.
abstract final class BackupKeeping {
  static const days = 7;
  static const weeks = 4;
  static const months = 6;

  /// Of [backups], those to let go, oldest last: never the first in the
  /// order above, nor one [kept] says is to stay (the one just written).
  static List<T> beyond<T>(
    List<KeptBackup<T>> backups, {
    required int current,
    bool Function(T item)? kept,
  }) {
    final ordered = inOrder(backups, current: current);
    final day = <int>{}, week = <int>{}, month = <int>{};
    final gone = <T>[];
    for (final (i, b) in ordered.indexed) {
      final d = dayOf(b.at);
      var stays = i == 0 || (kept?.call(b.item) ?? false);
      stays |= _take(day, d, days);
      stays |= _take(week, weekOf(d), weeks);
      stays |= _take(month, monthOf(b.at), months);
      if (!stays) gone.add(b.item);
    }
    return gone;
  }

  /// Takes [bucket] into [seen] when it is new there and fewer than
  /// [most] are: whether the backup stays for it.
  static bool _take(Set<int> seen, int bucket, int most) =>
      seen.length < most && seen.add(bucket);

  /// [backups] newest first, as [beyond] tells it.
  static List<KeptBackup<T>> inOrder<T>(
    List<KeptBackup<T>> backups, {
    required int current,
  }) {
    int group(KeptBackup<T> b) => switch (b.revision) {
      null => 1,
      final r when r > current => 2,
      _ => 0,
    };
    return [...backups]..sort((a, b) {
      final byGroup = group(a).compareTo(group(b));
      if (byGroup != 0) return byGroup;
      final byRevision = (b.revision ?? 0).compareTo(a.revision ?? 0);
      return byRevision != 0 ? byRevision : b.at.compareTo(a.at);
    });
  }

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
