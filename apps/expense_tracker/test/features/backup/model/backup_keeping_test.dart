import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter_test/flutter_test.dart';

/// The five backups of a book kept in a place, as BackupPlan.kt keeps them
/// (BackupPlanTest.kt checks the same cases: backup_keeping_cases.txt).
/// What the rules promise over whole histories:
/// test/scenarios/backup/backup_keeping_property_test.dart.
void main() {
  /// 9:00 on the [n]th day after Monday 2026-01-05, on the phone's clock.
  DateTime dayAt(int n) => DateTime(2026, 1, 5 + n, 9);

  /// A backup of lineage [lineage].
  KeptBackup<String> of(
    String item,
    int? revision,
    DateTime at, [
    String? l = 'L',
  ]) => (item: item, revision: revision, at: at, lineage: l);

  /// [n] daily backups `<name>0`… of lineage [l], the first on day [from].
  List<KeptBackup<String>> daily(
    String name,
    int n, {
    int from = 0,
    int revision = 0,
    String? l = 'L',
  }) => [
    for (var i = 0; i < n; i++) of('$name$i', revision + i, dayAt(from + i), l),
  ];

  List<String> keptOf(List<KeptBackup<String>> backups, String written) {
    final gone = BackupKeeping.beyond(
      backups,
      written: (item) => item == written,
    ).toSet();
    return [
      for (final b in backups)
        if (!gone.contains(b.item)) b.item,
    ];
  }

  test('five in all, at most three of them another lineage\'s newest', () {
    expect(BackupKeeping.most, 5);
    expect(BackupKeeping.others, 3);
  });

  test('a year of daily backups, as an older version kept them or not, is '
      'cut to the newest five at once', () {
    expect(keptOf(daily('d', 365), 'd364'), [
      'd360',
      'd361',
      'd362',
      'd363',
      'd364',
    ]);
    // A seventh kept of each month and week by the older rules.
    final sparse = [
      for (final i in [10, 40, 71, 99, 127, 134, 141, 143, 144, 145, 146])
        of('$i', i, dayAt(i)),
    ];
    expect(keptOf(sparse, '146'), ['141', '143', '144', '145', '146']);
  });

  test('five or fewer all stay', () {
    for (var n = 1; n <= 5; n++) {
      final few = daily('d', n);
      expect(keptOf(few, 'd${n - 1}'), hasLength(n));
    }
  });

  test('the newest is told by its revision, not the clock: one written '
      'while the clock was reset to 2016, or set a year on', () {
    final reset = [...daily('d', 30), of('2016', 30, DateTime(2016))];
    expect(keptOf(reset, '2016'), ['d26', 'd27', 'd28', 'd29', '2016']);
    // A year on, then the clock put right: the later ones are newer.
    final ahead = [
      ...daily('d', 10),
      of('ahead', 10, dayAt(375)),
      ...daily('e', 6, from: 11, revision: 11),
    ];
    expect(keptOf(ahead, 'e5'), ['e1', 'e2', 'e3', 'e4', 'e5']);
  });

  test('the one just written stays even where one of a higher revision is '
      'there already', () {
    final backups = daily('d', 30);
    expect(keptOf(backups, 'd3'), ['d3', 'd26', 'd27', 'd28', 'd29']);
  });

  test('just restored, the place still holds five: the new lineage\'s '
      'first and the newest four from before', () {
    final backups = [...daily('a', 30, l: 'A'), of('b0', 4, dayAt(30), 'B')];
    expect(keptOf(backups, 'b0'), ['a26', 'a27', 'a28', 'a29', 'b0']);
  });

  test('one of the five keeps the lineage before the restore once the new '
      'one has four', () {
    final backups = [
      ...daily('a', 30, revision: 500, l: 'A'),
      ...daily('b', 9, from: 30, l: 'B'),
    ];
    expect(keptOf(backups, 'b8'), ['a29', 'b5', 'b6', 'b7', 'b8']);
  });

  test('two phones writing into one place each keep the other\'s newest, '
      'whatever the revisions and however far one\'s clock is behind', () {
    final backups = [
      ...daily('a', 40, revision: 1000, l: 'A'),
      ...daily('b', 40, from: -365, revision: 300, l: 'B'),
    ];
    expect(keptOf(backups, 'a39'), ['a36', 'a37', 'a38', 'a39', 'b39']);
    expect(keptOf(backups, 'b39'), ['a39', 'b36', 'b37', 'b38', 'b39']);
  });

  test('with many lineages the three taken last keep their newest, and the '
      'book\'s own its two', () {
    final backups = [
      for (var l = 0; l < 6; l++) ...daily('$l.', 4, from: l * 30, l: 'L$l'),
    ];
    expect(keptOf(backups, '5.3'), ['2.3', '3.3', '4.3', '5.2', '5.3']);
    // Its own just begun: a fourth lineage's newest before a second of
    // the others.
    expect(keptOf([...backups, of('new', 9, dayAt(200), 'N')], 'new'), [
      '2.3',
      '3.3',
      '4.3',
      '5.3',
      'new',
    ]);
  });

  test('backups of one revision made over and over push out no older one, '
      'the one written last standing for them', () {
    final backups = [
      ...daily('d', 10),
      for (var i = 0; i < 6; i++)
        of('again$i', 9, dayAt(9).add(Duration(minutes: 1 + i))),
    ];
    expect(keptOf(backups, 'again5'), ['d5', 'd6', 'd7', 'd8', 'again5']);
    // With nothing else to keep, they fill the five, the last first.
    expect(
      keptOf([
        for (final b in backups)
          if (b.revision == 9) b,
      ], 'again5'),
      ['again1', 'again2', 'again3', 'again4', 'again5'],
    );
  });

  test('unread backups never go, and take none of the five', () {
    final backups = [
      for (var i = 0; i < 30; i++) of('u$i', null, dayAt(i), null),
      ...daily('d', 30),
    ];
    expect(keptOf(backups, 'd29'), [
      for (var i = 0; i < 30; i++) 'u$i',
      for (var i = 25; i < 30; i++) 'd$i',
    ]);
  });

  test('those from before backups carried a lineage stay until there are '
      'five that do, the last taken first', () {
    List<String> kept(int since) => keptOf([
      ...daily('o', 30, l: null),
      ...daily('d', since),
    ], 'd${since - 1}');
    expect(kept(1), ['o26', 'o27', 'o28', 'o29', 'd0']);
    expect(kept(4), ['o29', 'd0', 'd1', 'd2', 'd3']);
    expect(kept(5), ['d0', 'd1', 'd2', 'd3', 'd4']);
    // Before a second backup of one revision, which holds no other book.
    expect(
      keptOf([
        ...daily('o', 30, l: null),
        for (var i = 0; i < 6; i++) of('d$i', 1, dayAt(40 + i)),
      ], 'd5'),
      ['o26', 'o27', 'o28', 'o29', 'd5'],
    );
  });

  test('nothing goes while the one just written is not there, is unread or '
      'has no lineage', () {
    final backups = [
      ...daily('d', 30),
      of('unread', null, dayAt(31), null),
      of('old', 31, dayAt(31), null),
    ];
    for (final written in ['elsewhere', 'unread', 'old']) {
      expect(keptOf(backups, written), hasLength(32), reason: written);
    }
  });
}
