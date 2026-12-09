import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter_test/flutter_test.dart';

/// COR-06: the backups kept are the newest of the last days, weeks and
/// months, as BackupPlan.kt keeps them (BackupPlanTest.kt checks the same
/// numbers there, and the same cases: backup_keeping_cases.txt). What the
/// rules promise over whole histories:
/// test/scenarios/backup/backup_keeping_property_test.dart.
void main() {
  /// 9:00 on the [n]th day after Monday 2026-01-05, on the phone's clock.
  DateTime dayAt(int n) => DateTime(2026, 1, 5 + n, 9);

  /// A backup of lineage [lineage].
  KeptBackup<T> of<T>(T item, int? revision, DateTime at, [String? l = 'L']) =>
      (item: item, revision: revision, at: at, lineage: l);

  List<T> keptOf<T>(
    List<KeptBackup<T>> backups, {
    String? current = 'L',
    bool Function(T item)? kept,
  }) {
    final gone = BackupKeeping.beyond(
      backups,
      current: current,
      kept: kept,
    ).toSet();
    return [
      for (final b in backups)
        if (!gone.contains(b.item)) b.item,
    ];
  }

  test('7 days, 4 weeks and 6 months; two lineages in full, eight at '
      'least their newest', () {
    expect(BackupKeeping.days, 7);
    expect(BackupKeeping.weeks, 4);
    expect(BackupKeeping.months, 6);
    expect(BackupKeeping.fullLines, 2);
    expect(BackupKeeping.mostLines, 8);
  });

  test('a year of daily backups keeps a week of days, then weeks, then '
      'months: one from before a mistake found weeks later', () {
    final backups = [for (var i = 0; i < 365; i++) of(i, i, dayAt(i))];
    final kept = keptOf(backups);
    expect(kept, containsAll([for (var i = 358; i <= 364; i++) i]));
    expect(kept.length, lessThanOrEqualTo(7 + 4 + 6));
    // 2027-01-04 back to the newest of August 2026: about four months.
    expect(kept.first, 238);
    // Four weeks: the newest of each week back from the last.
    expect(kept, containsAll([356, 349]));
  });

  test('backups made weekly keep seven of them, then a month apart', () {
    final backups = [for (var i = 0; i < 40; i++) of(i, i, dayAt(i * 7))];
    final kept = keptOf(backups);
    expect(kept, containsAll([for (var i = 33; i <= 39; i++) i]));
    expect(kept.length, lessThan(7 + 6));
    expect(kept.first, lessThan(39 - 13));
  });

  test('a few backups all stay; several the same day keep the newest', () {
    final few = [for (var i = 0; i < 3; i++) of(i, i, dayAt(i))];
    expect(BackupKeeping.beyond(few, current: 'L'), isEmpty);
    final oneDay = [
      for (var i = 0; i < 5; i++) of(i, i, dayAt(0).add(Duration(minutes: i))),
    ];
    expect(BackupKeeping.beyond(oneDay, current: 'L'), [3, 2, 1, 0]);
  });

  test('COR-02: within a lineage the newest is told by its revision, not '
      'the clock: one written while the clock was reset to 2016, or set a '
      'year on, is never let go for being old, nor taken for the newest', () {
    final days = [for (var i = 0; i < 30; i++) of(i, i, dayAt(i))];
    final reset = [...days, of(30, 30, DateTime(2016))];
    expect(keptOf(reset), containsAll([30, 29, 24]));
    // A year on, then the clock put right: the later ones are newer.
    final ahead = [
      ...days.take(10),
      of(10, 10, dayAt(375)),
      for (var i = 11; i < 30; i++) of(i, i, dayAt(i)),
    ];
    expect(keptOf(ahead), containsAll([29, 23]));
  });

  test('the one just written stays whatever its place', () {
    final backups = [for (var i = 0; i < 30; i++) of(i, 5, dayAt(i))];
    final gone = BackupKeeping.beyond(
      backups,
      current: 'L',
      kept: (item) => item == 3,
    );
    expect(gone, isNot(contains(3)));
    expect(gone, contains(2));
  });

  test('without a lineage named, the one just written tells it', () {
    final backups = [
      for (var i = 0; i < 20; i++) of('a$i', 100 + i, dayAt(i), 'A'),
      for (var i = 0; i < 20; i++) of('b$i', i, dayAt(20 + i), 'B'),
    ];
    final kept = keptOf(backups, current: null, kept: (b) => b == 'a0');
    // A first, with its own days: a0, then the newest of A, a19.
    expect(kept, containsAll(['a0', 'a19', 'a13', 'b19']));
  });

  test('review 119: after a restore of an older book, its backups and those '
      'from before it each keep their newest, and days of their own', () {
    // A backup a day for 60 days, revisions 0 to 590; the book restored
    // to revision 300 (a new lineage), then the backup of 301 written.
    final backups = [
      for (var i = 0; i < 60; i++) of('d$i', i * 10, dayAt(i), 'A'),
      of('new', 301, dayAt(60), 'B'),
    ];
    final kept = keptOf(backups, current: 'B', kept: (b) => b == 'new');
    expect(kept, containsAll([for (var i = 53; i < 60; i++) 'd$i']));
    expect(kept, contains('new'));
    expect(kept.length, lessThanOrEqualTo(2 * (7 + 4 + 6)));
  });

  test('review 122 #1: restored twice, the book between the two restores '
      'keeps its newest and its days', () {
    final backups = [
      for (var i = 0; i < 60; i++) of('d$i', i * 10, dayAt(i), 'A'),
      for (var i = 0; i < 10; i++) of('m$i', 301 + i, dayAt(60 + i), 'B'),
      of('n', 101, dayAt(70), 'C'),
    ];
    final kept = keptOf(backups, current: 'C', kept: (b) => b == 'n');
    // B is the latest of the others: all ten (seven days and their weeks).
    expect(kept, containsAll([for (var i = 3; i < 10; i++) 'm$i']));
    // A keeps its newest at least.
    expect(kept, contains('d59'));
  });

  test('review 122 #4: two phones of one book writing into one folder keep '
      'their own: the higher revisions of one never push out the other', () {
    final backups = [
      for (var i = 0; i < 40; i++) ...[
        of('a$i', 1000 + i, dayAt(i).add(const Duration(minutes: 1)), 'A'),
        of('b$i', 300 + i, dayAt(i), 'B'),
      ],
    ];
    final kept = keptOf(backups, current: 'A', kept: (b) => b == 'a39');
    for (var i = 33; i < 40; i++) {
      expect(kept, containsAll(['a$i', 'b$i']));
    }
  });

  test('lineages after the first two keep their newest; after eight, none', () {
    final backups = [
      for (var l = 0; l < 12; l++)
        for (var i = 0; i < 5; i++) of('$l.$i', i, dayAt(l * 10 + i), 'L$l'),
    ];
    final kept = keptOf(backups, current: 'L11');
    // The book's own and the one before it: all five.
    for (final l in [11, 10]) {
      expect(kept, containsAll([for (var i = 0; i < 5; i++) '$l.$i']));
    }
    // The next six, latest first: the newest of each.
    for (var l = 4; l < 10; l++) {
      expect(kept.where((k) => k.startsWith('$l.')), ['$l.4']);
    }
    for (var l = 0; l < 4; l++) {
      expect(kept.where((k) => k.startsWith('$l.')), isEmpty);
    }
  });

  test('those written before backups carried a lineage keep their newest, '
      'and make way as the book\'s own take the days', () {
    final backups = [
      for (var i = 0; i < 30; i++) of('o$i', i, dayAt(i), null),
      of('n0', 31, dayAt(30)),
    ];
    final kept = keptOf(backups, kept: (b) => b == 'n0');
    expect(kept, containsAll(['n0', 'o29', 'o24']));
    // A week on, the book's own have the days.
    final later = [
      ...backups,
      for (var i = 1; i < 8; i++) of('n$i', 31 + i, dayAt(30 + i)),
    ];
    final after = keptOf(later, kept: (b) => b == 'n7');
    expect(after, contains('o29'), reason: 'their newest');
    expect(after, isNot(contains('o28')));
  });

  test('unread backups keep their newest and days of their own', () {
    final backups = [
      for (var i = 0; i < 30; i++) of('r$i', i, dayAt(i)),
      of('unread', null, dayAt(10), null),
      of('unread2', null, dayAt(9), null),
    ];
    expect(keptOf(backups), containsAll(['unread', 'unread2', 'r29']));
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
