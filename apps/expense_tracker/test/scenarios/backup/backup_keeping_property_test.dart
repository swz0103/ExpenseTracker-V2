import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the keeping rules promise, checked after every
/// prune of thousands of made-up histories of one folder: backups
/// written, the book changed, restored to any backup there (once, twice,
/// many times), the clock set on and back, several backups a day, files
/// that cannot be read, a book from before backups carried their history,
/// and two phones writing the same book's backups into one folder.
///
/// The thousands of histories are tagged `fuzz` (dart_test.yaml): a quick
/// loop may leave them out with `--exclude-tags fuzz`; CI and the full
/// run (`--exclude-tags timing`) run them. The cases
/// written out and the reviews' fixed histories below are not.
void main() {
  test('thousands of histories: every prune keeps what it promises', () {
    var prunes = 0;
    for (var seed = 0; seed < 2000; seed++) {
      prunes += _History(seed).run();
    }
    expect(prunes, greaterThan(50000));
  }, tags: ['fuzz']);

  test('the cases BackupPlanTest.kt keeps alike are what the app keeps '
      '(written again with WRITE_BACKUP_CASES=1)', () {
    final file = File('test/fixtures/backup_keeping_cases.txt');
    final cases = _cases();
    if (Platform.environment['WRITE_BACKUP_CASES'] == '1') {
      file.writeAsStringSync(cases);
    }
    expect(file.readAsStringSync(), cases);
  });

  test('restored twice, the book before each restore is still there, and '
      'the folder holds five', () {
    final h = _History.fixed();
    // A backup a day for 60 days, revisions 0 to 590.
    for (var i = 0; i < 60; i++) {
      h.phones.single.revision = i * 10;
      h.write(h.phones.single);
      h.nextDay();
    }
    final first = h.phones.single.lineage;
    // Restored to 300; ten days of changes, a backup each.
    h.restoreTo(h.phones.single, h.folder.first, revision: 300);
    for (var i = 0; i < 10; i++) {
      h.phones.single.revision++;
      h.write(h.phones.single);
      h.nextDay();
    }
    final between = h.phones.single.lineage;
    // Restored again, to 100: the first backup after it.
    h.restoreTo(h.phones.single, h.folder.first, revision: 100);
    h.phones.single.revision++;
    h.write(h.phones.single);
    expect(h.folder, hasLength(5));
    expect([
      for (final f in h.folder) (f.lineage, f.revision),
    ], containsAll([(first, 590), (between, 310), ('L2', 101)]));
  });

  test('two phones writing one book into one folder share the five, each '
      'keeping the other\'s newest', () {
    final h = _History.fixed();
    final a = h.phones.single;
    for (var i = 0; i < 5; i++) {
      a.revision += 10;
      h.write(a);
      h.nextDay();
    }
    final b = h.newPhone(from: h.folder.last);
    a.revision = 1000;
    b.revision = 300;
    for (var i = 0; i < 40; i++) {
      a.revision++;
      h.write(a);
      b.revision++;
      h.write(b);
      h.nextDay();
      if (i < 3) continue;
      expect(h.folder, hasLength(5));
      expect([
        for (final f in h.folder) (f.lineage, f.revision),
      ], containsAll([(a.lineage, a.revision), (b.lineage, b.revision)]));
    }
  });

  group('the folders once kept wrongly', () {
    final folders = _onceWrong();
    Set<String> left(String folder) {
      final all = folders[folder]!;
      final gone = BackupKeeping.beyond(all, written: (s) => s == 'LA@600');
      return {
        for (final x in all)
          if (!gone.contains(x.item)) x.item,
      };
    }

    test('A pruning keeps B\'s newest though B\'s clock is a year behind, '
        'and the newest from before its own restore', () {
      expect(left('b1'), {'LA@600', 'LA@599', 'LA@598', 'LB@300', 'LA0@489'});
    });

    test('with eight other lineages, the three taken last keep theirs', () {
      expect(left('b1b'), {'LA@600', 'LA@599', 'LA0@489', 'O0@100', 'O1@101'});
    });

    test('every header but the one written unread: none let go', () {
      expect(left('b2'), hasLength(41));
    });

    test('those from before backups carried a lineage make room for the '
        'five that do', () {
      expect(left('legacy'), {for (var r = 596; r <= 600; r++) 'LA@$r'});
    });
  });
}

/// The folders once kept wrongly, the backup `LA@600` just
/// written in each: phone A restored once (LA0 before, LA now) and
/// phone B writing into the same folder, its clock a year behind (`b1`);
/// six lineages of restores more (`b1b`); every header but the one
/// written unread (`b2`); a year of backups from before they carried a
/// lineage (`legacy`).
Map<String, List<KeptBackup<String>>> _onceWrong() {
  final base = DateTime.utc(2026, 12, 9, 12);
  DateTime at(int day) => base.add(Duration(days: day));
  KeptBackup<String> b(String line, int revision, int day) =>
      (item: '$line@$revision', revision: revision, at: at(day), lineage: line);
  final la = [for (var d = -10; d <= 0; d++) b('LA', 600 + d, d)];
  final b1 = [
    for (var d = -40; d <= -11; d++) b('LA0', 500 + d, d),
    ...la,
    for (var d = -40; d <= 0; d++) b('LB', 300 + d, d - 365),
  ];
  return {
    'b1': b1,
    'b1b': [...b1, for (var k = 0; k < 6; k++) b('O$k', 100 + k, -60 - k)],
    'b2': [
      for (var d = -40; d <= -1; d++)
        (item: 'x$d', revision: null, at: at(d), lineage: null),
      b('LA', 600, 0),
    ],
    'legacy': [
      for (var d = -400; d <= -11; d++)
        (item: 'old$d', revision: 400 + d, at: at(d), lineage: null),
      ...la,
    ],
  };
}

/// Prunes of the made-up histories, for BackupPlanTest.kt to keep alike:
/// each case the index of the one just written,
/// then each backup as handed (`b revision minutes lineage`, `-` for
/// none; minutes since 1970 UTC), then the indexes let go, in the
/// order let go.
String _cases() {
  final out = StringBuffer(
    '# backup_keeping_property_test.dart writes these; '
    'BackupPlanTest.kt keeps them alike.\n',
  );
  var count = 0;
  for (var seed = 0; count < 160; seed++) {
    final history = _History(seed);
    var seen = 0;
    history.onPrune = (before, written, gone) {
      final lines = {
        for (final f in before)
          if (f.read) f.lineage else 'unread',
      };
      if (count >= 160 || gone.isEmpty || lines.length < 2) return;
      if (seen++ % 5 != 0) return;
      count++;
      out.writeln(
        'case s${seed}p${history._prunes} ${before.indexOf(written)}',
      );
      for (final f in before) {
        out.writeln(
          'b ${f.read ? f.revision : '-'} '
          '${f.at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute} '
          '${f.read ? f.lineage ?? '-' : '-'}',
        );
      }
      out.writeln(['gone', for (final f in gone) before.indexOf(f)].join(' '));
    };
    history.run();
  }
  for (final MapEntry(key: name, value: folder) in _onceWrong().entries) {
    final items = [for (final x in folder) x.item];
    out.writeln('case wrong-$name ${items.indexOf('LA@600')}');
    for (final x in folder) {
      out.writeln(
        'b ${x.revision ?? '-'} '
        '${x.at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute} '
        '${x.lineage ?? '-'}',
      );
    }
    final gone = BackupKeeping.beyond(folder, written: (s) => s == 'LA@600');
    out.writeln(['gone', for (final g in gone) items.indexOf(g)].join(' '));
  }
  return out.toString();
}

/// A backup in the made-up folder: its [lineage] null when written before
/// backups carried one, and both it and [revision] unread when the file
/// cannot be read.
final class _File {
  _File(this.id, this.lineage, this.revision, this.at, {required this.read});
  final int id;
  final String? lineage;
  final int revision;
  final DateTime at;
  final bool read;

  @override
  String toString() =>
      '#$id ${lineage ?? '-'} r$revision ${at.toIso8601String()}'
      '${read ? '' : ' unread'}';
}

/// A phone writing the book's backups: the book's [lineage] and
/// [revision], and how many days its clock is off by.
final class _Phone {
  _Phone(this.lineage, this.revision);
  String? lineage;
  int revision;
  int clockOff = 0;
}

final class _History {
  _History(this.seed) : _random = Random(seed) {
    phones.add(_Phone(_random.nextInt(4) == 0 ? null : _newLineage(), 0));
  }

  _History.fixed() : seed = -1, _random = Random(0) {
    phones.add(_Phone(_newLineage(), 0));
  }

  final int seed;
  final Random _random;
  final folder = <_File>[];
  final phones = <_Phone>[];
  var _ids = 0;
  var _lineages = 0;
  var _day = 0;
  var _minute = 0;
  var _prunes = 0;

  /// Told of each prune: the backups handed, the one just written and
  /// those let go, in the order let go.
  void Function(List<_File> before, _File written, List<_File> gone)? onPrune;

  String _newLineage() => 'L${_lineages++}';

  /// Real time: noon or so (11:00 to 13:00 UTC) of a day from 2026-01-05.
  DateTime get _now =>
      DateTime.utc(2026, 1, 5 + _day, 11).add(Duration(minutes: _minute));

  void nextDay() {
    _day++;
    _minute = 0;
  }

  int run() {
    final steps = 100 + _random.nextInt(300);
    for (var i = 0; i < steps; i++) {
      final phone = phones[_random.nextInt(phones.length)];
      final roll = _random.nextDouble();
      if (roll < 0.40) {
        write(phone);
      } else if (roll < 0.62) {
        phone.revision += 1 + _random.nextInt(30);
      } else if (roll < 0.82) {
        _minute += 1 + _random.nextInt(40);
        if (_minute > 120) nextDay();
      } else if (roll < 0.88) {
        _day += _random.nextBool() ? 1 : 2 + _random.nextInt(40);
        _minute = 0;
      } else if (roll < 0.92) {
        final readable = folder.where((f) => f.read).toList();
        if (readable.isNotEmpty) {
          final to = readable[_random.nextInt(readable.length)];
          restoreTo(
            phone,
            to,
            // As the app does, on from above what the phone stood at; or
            // at the backup's own (a book restored on another phone).
            revision: _random.nextBool()
                ? to.revision
                : max(to.revision, phone.revision) + 1,
          );
        }
      } else if (roll < 0.96) {
        const offs = [0, 0, 0, -1, -3, -30, -400, -3650, 1, 3, 40, 365];
        phone.clockOff = offs[_random.nextInt(offs.length)];
      } else if (roll < 0.97 && phones.length == 1) {
        final readable = folder.where((f) => f.read).toList();
        if (readable.isNotEmpty) {
          newPhone(from: readable[_random.nextInt(readable.length)]);
        }
      } else if (roll < 0.98 && phone.lineage == null) {
        // The app brought up to one that marks backups with their history.
        phone.lineage = _newLineage();
      }
    }
    return _prunes;
  }

  _Phone newPhone({required _File from}) {
    final phone = _Phone(_newLineage(), from.revision + 1);
    phones.add(phone);
    return phone;
  }

  void restoreTo(_Phone phone, _File to, {required int revision}) {
    phone
      ..lineage = _newLineage()
      ..revision = revision;
  }

  void write(_Phone phone) {
    final at = _now.add(Duration(days: phone.clockOff));
    final read = seed < 0 || _random.nextInt(25) != 0;
    final file = _File(_ids++, phone.lineage, phone.revision, at, read: read);
    folder.add(file);
    final before = [...folder];
    final let = _prune(before, file);
    final gone = let.toSet();
    folder.removeWhere(gone.contains);
    _prunes++;
    onPrune?.call(before, file, let);
    _check(before, folder, file);
  }

  /// The rules under test, as the app's folders use them.
  static List<_File> _prune(List<_File> files, _File written) =>
      BackupKeeping.beyond([
        for (final f in files)
          (
            item: f,
            revision: f.read ? f.revision : null,
            at: f.at,
            lineage: f.read ? f.lineage : null,
          ),
      ], written: (f) => f == written);

  void _check(List<_File> before, List<_File> after, _File written) {
    String where() =>
        'seed $seed, prune $_prunes, written $written\n'
        'before:\n  ${before.join('\n  ')}\nafter:\n  ${after.join('\n  ')}';
    final kept = after.toSet();
    void holds(bool right, String what) {
      if (!right) fail('$what: ${where()}');
    }

    bool told(_File f) => f.read && f.lineage != null;
    // 1. The one just written stays, and so do all unread this time.
    holds(kept.contains(written), 'written let go');
    for (final f in before) {
      holds(f.read || kept.contains(f), '$f let go');
    }
    // 2. While the one written is not told apart itself, none goes.
    if (!told(written)) return holds(kept.length == before.length, 'some go');
    // 3. Five in all, as long as there are so many.
    final theirs = before.where(told).toList();
    final stay = after.where(told).toList();
    final all = before.where((f) => f.read).length;
    final five = after.where((f) => f.read).length;
    holds(five == min(5, all), '$five stay');
    // Those from before backups carried a lineage make room first: one of
    // them stays only while every other book there does.
    if (five > stay.length) {
      Set<(String?, int)> books(List<_File> files) => {
        for (final f in files) (f.lineage, f.revision),
      };
      holds(books(stay).length == books(theirs).length, 'an older one stays');
    }
    final lineages = {for (final f in theirs) f.lineage!};
    Set<int> revisions(List<_File> files, String lineage) => {
      for (final f in files)
        if (f.lineage == lineage) f.revision,
    };
    var lost = false;
    for (final lineage in lineages) {
      // 4. In a lineage no revision goes while a lower one stays, whatever
      // the clock said; only the one just written stays out of turn.
      final had = revisions(theirs, lineage);
      final have = revisions(stay, lineage);
      final gone = had.difference(have);
      lost = lost || gone.isNotEmpty;
      final low = {
        for (final r in have)
          if (lineage != written.lineage || r != written.revision) r,
      };
      if (gone.isNotEmpty && low.isNotEmpty) {
        holds(gone.reduce(max) < low.reduce(min), 'out of turn in $lineage');
      }
    }
    // 5. None stays for a book that is there already while another went.
    final distinct = {for (final f in stay) (f.lineage, f.revision)};
    lost = lost || before.any((f) => f.read && !told(f) && !kept.contains(f));
    holds(!lost || distinct.length == stay.length, 'one twice, another gone');
    // 6. Of the other lineages the three taken last keep their newest; the
    // book's own keeps what that leaves, and the others no second of theirs
    // while one of its own had to go.
    final others = lineages.difference({written.lineage}).toList();
    DateTime last(String lineage) {
      final own = theirs.where((f) => f.lineage == lineage);
      final newest = own.map((f) => f.revision).reduce(max);
      return own
          .where((f) => f.revision == newest)
          .map((f) => f.at)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }

    final ranked = others..sort((a, b) => last(b).compareTo(last(a)));
    for (final (i, lineage) in ranked.take(3).indexed) {
      // Two taken last at the same minute: either may be the third.
      final tie = ranked.length > 3 && last(lineage) == last(ranked[3]);
      holds(
        tie || revisions(stay, lineage).isNotEmpty,
        '$lineage, other lineage ${i + 1}, gone whole',
      );
    }
    final own = revisions(theirs, written.lineage!);
    final ownHave = revisions(stay, written.lineage!);
    holds(
      ownHave.length >= min(own.length, 5 - min(3, others.length)),
      '${ownHave.length} of its own stay',
    );
    if (ownHave.length < own.length) {
      for (final lineage in others) {
        holds(revisions(stay, lineage).length <= 1, 'two of $lineage stay');
      }
    }
  }
}
