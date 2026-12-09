import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter_test/flutter_test.dart';

/// COR-06: the backups kept are the newest of the last days, weeks and
/// months, as BackupPlan.kt keeps them (BackupPlanTest.kt checks the same
/// numbers there).
void main() {
  /// 9:00 on the [n]th day after Monday 2026-01-05, on the phone's clock.
  DateTime dayAt(int n) => DateTime(2026, 1, 5 + n, 9);

  List<int> keptOf(List<KeptBackup<int>> backups, {required int current}) {
    final gone = BackupKeeping.beyond(backups, current: current).toSet();
    return [
      for (final b in backups)
        if (!gone.contains(b.item)) b.item,
    ];
  }

  test('7 days, 4 weeks and 6 months', () {
    expect(BackupKeeping.days, 7);
    expect(BackupKeeping.weeks, 4);
    expect(BackupKeeping.months, 6);
  });

  test('a year of daily backups keeps a week of days, then weeks, then '
      'months: one from before a mistake found weeks later', () {
    final backups = [
      for (var i = 0; i < 365; i++) (item: i, revision: i, at: dayAt(i)),
    ];
    final kept = keptOf(backups, current: 364);
    expect(kept, containsAll([for (var i = 358; i <= 364; i++) i]));
    expect(kept.length, lessThanOrEqualTo(7 + 4 + 6));
    // 2027-01-04 back to the newest of August 2026: about four months.
    expect(kept.first, 238);
    // Four weeks: the newest of each week back from the last.
    expect(kept, containsAll([356, 349]));
  });

  test('backups made weekly keep seven of them, then a month apart', () {
    final backups = [
      for (var i = 0; i < 40; i++) (item: i, revision: i, at: dayAt(i * 7)),
    ];
    final kept = keptOf(backups, current: 39);
    expect(kept, containsAll([for (var i = 33; i <= 39; i++) i]));
    expect(kept.length, lessThan(7 + 6));
    expect(kept.first, lessThan(39 - 13));
  });

  test('a few backups all stay; several the same day keep the newest', () {
    final few = [
      for (var i = 0; i < 3; i++) (item: i, revision: i, at: dayAt(i)),
    ];
    expect(BackupKeeping.beyond(few, current: 2), isEmpty);
    final oneDay = [
      for (var i = 0; i < 5; i++)
        (item: i, revision: i, at: dayAt(0).add(Duration(minutes: i))),
    ];
    expect(BackupKeeping.beyond(oneDay, current: 4), [3, 2, 1, 0]);
  });

  test('COR-02: the newest is told by its revision, not the clock: one '
      'written while the clock was reset to 2016, or set a year on, is '
      'never let go for being old, nor taken for the newest', () {
    final days = [
      for (var i = 0; i < 30; i++) (item: i, revision: i, at: dayAt(i)),
    ];
    final reset = [...days, (item: 30, revision: 30, at: DateTime(2016))];
    expect(BackupKeeping.beyond(reset, current: 30), isNot(contains(30)));
    expect(BackupKeeping.inOrder(reset, current: 30).first.item, 30);
    // A year on, then the clock put right: the later ones are newer.
    final ahead = [
      ...days.take(10),
      (item: 10, revision: 10, at: dayAt(375)),
      for (var i = 11; i < 30; i++) (item: i, revision: i, at: dayAt(i)),
    ];
    final order = BackupKeeping.inOrder(ahead, current: 29);
    expect(order.first.item, 29);
    expect(BackupKeeping.beyond(ahead, current: 29), isNot(contains(29)));
  });

  test('the one just written stays whatever its place', () {
    final backups = [
      for (var i = 0; i < 30; i++) (item: i, revision: 5, at: dayAt(i)),
    ];
    final gone = BackupKeeping.beyond(
      backups,
      current: 5,
      kept: (item) => item == 3,
    );
    expect(gone, isNot(contains(3)));
    expect(gone, contains(2));
  });

  test('those of a revision past the book, from before a restore of an '
      'older one, come after the book\'s own; unread ones between', () {
    final backups = [
      (item: 'before', revision: 110, at: dayAt(5)),
      (item: 'unread', revision: null, at: dayAt(9)),
      (item: 'now', revision: 51, at: dayAt(10)),
      (item: 'then', revision: 50, at: dayAt(8)),
    ];
    expect(
      [for (final b in BackupKeeping.inOrder(backups, current: 51)) b.item],
      ['now', 'then', 'unread', 'before'],
    );
    // After a restore, the new ones are not let go for the old ones.
    final restored = [
      for (var i = 0; i < 20; i++)
        (item: 'old$i', revision: 100 + i, at: dayAt(i)),
      for (var i = 0; i < 10; i++)
        (item: 'new$i', revision: 50 + i, at: dayAt(20 + i)),
    ];
    final gone = BackupKeeping.beyond(restored, current: 59);
    expect(gone, isNot(contains('new9')));
    expect(gone, isNot(contains('new3')));
  });

  test('review 119: after a restore of an older book, the first backup '
      'pruned keeps the newest of those from before it, by days, weeks and '
      'months of their own', () {
    // A backup a day for 60 days, revisions 0 to 590; the book restored
    // to revision 300, then the backup of 301 written.
    final backups = [
      for (var i = 0; i < 60; i++)
        (item: 'd$i', revision: i * 10, at: dayAt(i)),
      (item: 'new', revision: 301, at: dayAt(60)),
    ];
    final gone = BackupKeeping.beyond(
      backups,
      current: 301,
      kept: (item) => item == 'new',
    ).toSet();
    // Those from before the restore: the newest day, and a week of days.
    for (var i = 53; i < 60; i++) {
      expect(gone, isNot(contains('d$i')), reason: 'd$i');
    }
    // The book's own as it is now keep theirs too.
    expect(gone, isNot(contains('new')));
    expect(gone, isNot(contains('d30')));
    final kept = [
      for (final b in backups)
        if (!gone.contains(b.item)) b.item,
    ];
    expect(kept.length, lessThanOrEqualTo(2 * (7 + 4 + 6)));
  });

  test('unread backups keep their newest and days of their own', () {
    final backups = [
      for (var i = 0; i < 30; i++) (item: 'r$i', revision: i, at: dayAt(i)),
      (item: 'unread', revision: null, at: dayAt(10)),
    ];
    expect(
      BackupKeeping.beyond(backups, current: 29),
      isNot(contains('unread')),
    );
  });

  test('days, weeks (Monday to Sunday) and months', () {
    expect(BackupKeeping.dayOf(DateTime(1970, 1, 1, 12)), 0);
    expect(BackupKeeping.dayOf(DateTime(1969, 12, 31, 23)), -1);
    // 1970-01-01 was a Thursday.
    expect(BackupKeeping.weekOf(-3), 0);
    expect(BackupKeeping.weekOf(3), 0);
    expect(BackupKeeping.weekOf(4), 1);
    expect(BackupKeeping.weekOf(-4), -1);
    final monday = BackupKeeping.dayOf(DateTime(2026, 1, 5));
    final sunday = BackupKeeping.dayOf(DateTime(2026, 1, 11, 23));
    expect(BackupKeeping.weekOf(monday), BackupKeeping.weekOf(sunday));
    expect(BackupKeeping.weekOf(monday), BackupKeeping.weekOf(sunday + 1) - 1);
    expect(BackupKeeping.monthOf(DateTime(2026, 2, 4)), 2026 * 12 + 1);
  });
}
