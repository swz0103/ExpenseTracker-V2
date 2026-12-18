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
    bool Function(T item)? kept,
    int? lineages,
  }) {
    final gone = BackupKeeping.beyond(
      backups,
      kept: kept,
      lineages: lineages,
    ).toSet();
    return [
      for (final b in backups)
        if (!gone.contains(b.item)) b.item,
    ];
  }

  test('7 days, 4 weeks and 6 months, for each lineage', () {
    expect(BackupKeeping.days, 7);
    expect(BackupKeeping.weeks, 4);
    expect(BackupKeeping.months, 6);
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
    expect(BackupKeeping.beyond(few), isEmpty);
    final oneDay = [
      for (var i = 0; i < 5; i++) of(i, i, dayAt(0).add(Duration(minutes: i))),
    ];
    expect(BackupKeeping.beyond(oneDay), [3, 2, 1, 0]);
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
    final gone = BackupKeeping.beyond(backups, kept: (item) => item == 3);
    expect(gone, isNot(contains(3)));
    expect(gone, contains(2));
  });

  test('review 119: after a restore of an older book, its backups and those '
      'from before it each keep their newest, and days of their own', () {
    // A backup a day for 60 days, revisions 0 to 590; the book restored
    // to revision 300 (a new lineage), then the backup of 301 written.
    final backups = [
      for (var i = 0; i < 60; i++) of('d$i', i * 10, dayAt(i), 'A'),
      of('new', 301, dayAt(60), 'B'),
    ];
    final kept = keptOf(backups, kept: (b) => b == 'new');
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
    final kept = keptOf(backups, kept: (b) => b == 'n');
    // B is the latest of the others: all ten (seven days and their weeks).
    expect(kept, containsAll([for (var i = 3; i < 10; i++) 'm$i']));
    // A keeps its newest, and its days (review 130 #3).
    expect(kept, containsAll([for (var i = 53; i < 60; i++) 'd$i']));
  });

  test('review 122 #4: two phones of one book writing into one folder keep '
      'their own: the higher revisions of one never push out the other', () {
    final backups = [
      for (var i = 0; i < 40; i++) ...[
        of('a$i', 1000 + i, dayAt(i).add(const Duration(minutes: 1)), 'A'),
        of('b$i', 300 + i, dayAt(i), 'B'),
      ],
    ];
    final kept = keptOf(backups, kept: (b) => b == 'a39');
    for (var i = 33; i < 40; i++) {
      expect(kept, containsAll(['a$i', 'b$i']));
    }
  });

  test('review 130 #3: however many lineages, each keeps its days, weeks '
      'and months, whatever its phone\'s clock said', () {
    final backups = [
      for (var l = 0; l < 12; l++)
        for (var i = 0; i < 5; i++)
          of('$l.$i', i, dayAt(l * 10 + i - (l.isEven ? 365 : 0)), 'L$l'),
    ];
    final kept = keptOf(backups, kept: (b) => b == '11.4');
    expect(kept, hasLength(backups.length));
    // One lineage's many backups never make another's go.
    final more = [
      ...backups,
      for (var i = 0; i < 400; i++) of('x$i', 1000 + i, dayAt(i), 'X'),
    ];
    final after = keptOf(more);
    for (final b in backups) {
      expect(after, contains(b.item));
    }
    expect(after.where((k) => k.startsWith('x')).length, lessThanOrEqualTo(17));
  });

  test('the app\'s own backups keep three lineages: the one just written '
      'and the two used last; older ones go whole', () {
    expect(BackupKeeping.ownLineages, 3);
    // Five restores, each a lineage of ten daily backups, a month apart;
    // the newest lineage is the book's own, its last backup just written.
    final backups = [
      for (var l = 0; l < 6; l++)
        for (var i = 0; i < 10; i++) of('$l.$i', i, dayAt(l * 30 + i), 'L$l'),
      // Older versions' backups and unread ones still never go.
      of('old', 1, dayAt(0), null),
      of('unread', null, dayAt(0), null),
    ];
    final kept = keptOf(
      backups,
      kept: (b) => b == '5.9',
      lineages: BackupKeeping.ownLineages,
    );
    final lineagesKept = {
      for (final k in kept)
        if (k.contains('.')) k.split('.').first,
    };
    expect(lineagesKept, {'5', '4', '3'});
    expect(kept, containsAll(['5.9', '4.9', '3.9', 'old', 'unread']));
    // Each lineage kept is still tiered as before.
    expect(
      kept.where((k) => k.startsWith('4.')),
      keptOf([
        for (final b in backups)
          if (b.lineage == 'L4') b,
      ]),
    );
    // Without the limit, every lineage stays.
    expect({
      for (final k in keptOf(backups, kept: (b) => b == '5.9'))
        if (k.contains('.')) k.split('.').first,
    }, hasLength(6));
  });

  test('the lineage of the one just written stays whatever its clock '
      'said', () {
    final backups = [
      for (var l = 0; l < 4; l++) of('$l', l, dayAt(100 + l), 'L$l'),
      // Written now by a clock set a year back.
      of('now', 1, dayAt(-365), 'N'),
    ];
    final kept = keptOf(backups, kept: (b) => b == 'now', lineages: 2);
    expect(kept, ['3', 'now']);
  });

  test('review 130 #6: those written before backups carried a lineage are '
      'never let go here: the history before the upgrade keeps its newest', () {
    final backups = [
      for (var i = 0; i < 30; i++) of('o$i', i, dayAt(i), null),
      for (var i = 0; i < 40; i++) of('n$i', 31 + i, dayAt(30 + i)),
    ];
    final kept = keptOf(backups, kept: (b) => b == 'n39');
    expect(kept, containsAll([for (var i = 0; i < 30; i++) 'o$i']));
    expect(kept, isNot(contains('n0')), reason: 'the lineage still tiered');
  });

  test('review 130 #4: unread backups are never let go, and make none go', () {
    final backups = [
      for (var i = 0; i < 30; i++) of('r$i', i, dayAt(i)),
      for (var i = 0; i < 30; i++) of('u$i', null, dayAt(i), null),
    ];
    final kept = keptOf(backups);
    expect(kept, containsAll([for (var i = 0; i < 30; i++) 'u$i']));
    final alone = keptOf([for (var i = 0; i < 30; i++) of('r$i', i, dayAt(i))]);
    expect(kept.where((k) => k.startsWith('r')), alone);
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
