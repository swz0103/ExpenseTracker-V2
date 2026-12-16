import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter_test/flutter_test.dart';

/// WP4-B3, WP4-B4: what the keeping rules promise, checked after every
/// prune of thousands of made-up histories of one folder: backups
/// written, the book changed, restored to any backup there (once, twice,
/// many times), the clock set on and back, several backups a day, files
/// that cannot be read, a book from before backups carried their history,
/// and two phones writing the same book's backups into one folder
/// (reviews 119, 122 and 130).
///
/// The thousands of histories are tagged `fuzz` (dart_test.yaml): a quick
/// loop may leave them out with `--exclude-tags fuzz`; CI and the full
/// run (`--exclude-tags timing`) run them (review 159 R159-7). The cases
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

  test('review 122 #1: restored twice, the backups between the two '
      'restores are not all let go', () {
    final h = _History.fixed();
    // A backup a day for 60 days, revisions 0 to 590.
    for (var i = 0; i < 60; i++) {
      h.phones.single.revision = i * 10;
      h.write(h.phones.single);
      h.nextDay();
    }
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
    expect(
      h.folder.where((f) => f.lineage == between),
      isNotEmpty,
      reason: 'the book as it stood before the second restore',
    );
  });

  test('review 122 #4: two phones writing one book into one folder each '
      'keep their own days, weeks and months', () {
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
    }
    final ofB = h.folder.where((f) => f.lineage == b.lineage).length;
    expect(ofB, greaterThanOrEqualTo(7), reason: 'B\'s last week at least');
  });

  group('review 130', () {
    final folders = _review130();
    Set<String> left(List<KeptBackup<String>> all, String line) {
      final gone = BackupKeeping.beyond(all, kept: (s) => s == 'LA@600');
      return {
        for (final x in all)
          if (x.lineage == line && !gone.contains(x.item)) x.item,
      };
    }

    test('#3: A pruning keeps B\'s days, weeks and months whatever B\'s '
        'clock says', () {
      final b1 = folders['b1']!;
      expect(left(b1, 'LB'), contains('LB@300'));
      expect(left(b1, 'LB'), hasLength(greaterThanOrEqualTo(7)));
      expect(
        left(b1, 'LB'),
        left([...b1.where((x) => x.lineage == 'LB')], 'LB'),
      );
    });

    test('#3: six more lineages of restores make none of B\'s go', () {
      final b1b = folders['b1b']!;
      expect(left(b1b, 'LB'), left(folders['b1']!, 'LB'));
      for (var k = 0; k < 6; k++) {
        expect(left(b1b, 'O$k'), {'O$k@${100 + k}'});
      }
    });

    test('#4: every header but the one written unread: none let go', () {
      expect(
        BackupKeeping.beyond(folders['b2']!, kept: (s) => s == 'LA@600'),
        isEmpty,
      );
    });

    test('#6: those from before backups carried a lineage stay, the '
        'newest of the history before the upgrade with them', () {
      final gone = BackupKeeping.beyond(
        folders['legacy']!,
        kept: (s) => s == 'LA@600',
      );
      expect(gone, isNotEmpty);
      expect(gone, everyElement(startsWith('LA@')));
    });
  });
}

/// The folders of review 130's findings, the backup `LA@600` just
/// written in each: phone A restored once (LA0 before, LA now) and
/// phone B writing into the same folder, its clock a year behind (`b1`);
/// six lineages of restores more (`b1b`); every header but the one
/// written unread (`b2`); a year of backups from before they carried a
/// lineage (`legacy`).
Map<String, List<KeptBackup<String>>> _review130() {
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
/// none; minutes since 1970 UTC, all between 11:00 and 13:00 UTC, so the
/// same day in any zone within 11 hours), then the indexes let go, in the
/// order let go.
String _cases() {
  final out = StringBuffer(
    '# WP4-B4: backup_keeping_property_test.dart writes these; '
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
  for (final MapEntry(key: name, value: folder) in _review130().entries) {
    final items = [for (final x in folder) x.item];
    out.writeln('case review130$name ${items.indexOf('LA@600')}');
    for (final x in folder) {
      out.writeln(
        'b ${x.revision ?? '-'} '
        '${x.at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute} '
        '${x.lineage ?? '-'}',
      );
    }
    final gone = BackupKeeping.beyond(folder, kept: (s) => s == 'LA@600');
    out.writeln(['gone', for (final g in gone) items.indexOf(g)].join(' '));
  }
  return out.toString();
}

/// The most backups a lineage keeps: the newest, then 7 days, 4 weeks
/// and 6 months (one backup may stand for several).
const _perLineage = 1 + 7 + 4 + 6;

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

  /// Real time: noon or so (11:00 to 13:00 UTC) of a day from Monday
  /// 2026-01-05, so a day here is the same day in any time zone ±11 h.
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
      ], kept: (f) => f == written);

  void _check(List<_File> before, List<_File> after, _File written) {
    String where() =>
        'seed $seed, prune $_prunes, written $written\n'
        'before:\n  ${before.join('\n  ')}\nafter:\n  ${after.join('\n  ')}';
    final kept = after.toSet();
    // 1. The one just written stays.
    if (!kept.contains(written)) fail('written let go: ${where()}');
    // 2. Those that cannot be told apart by lineage all stay: unread this
    // time (review 130 #4), or written before backups carried one
    // (review 130 #6).
    for (final f in before) {
      if ((!f.read || f.lineage == null) && !kept.contains(f)) {
        fail('$f let go: ${where()}');
      }
    }
    // 3. Each lineage keeps exactly what its days, weeks and months keep
    // of it alone, its newest among them, whichever phone prunes, however
    // many lineages and whatever the other phones' clocks say (review 130
    // #3): no lineage's backups ever make another's go.
    final lineages = <String, List<_File>>{};
    for (final f in before) {
      if (f.read && f.lineage != null) {
        (lineages[f.lineage!] ??= []).add(f);
      }
    }
    for (final MapEntry(key: lineage, value: files) in lineages.entries) {
      final want = {..._classic(files), if (files.contains(written)) written};
      final have = {
        for (final f in after)
          if (f.read && f.lineage == lineage) f,
      };
      if (want.length != have.length || !have.containsAll(want)) {
        fail('$lineage kept $have, not $want: ${where()}');
      }
      // 4. However long its history, a lineage holds a bounded number.
      if (have.length > _perLineage + 1) {
        fail('${have.length} of $lineage kept: ${where()}');
      }
    }
  }

  /// What 7 days, 4 weeks and 6 months keep of one lineage's [files] on
  /// their own: newest first by revision, then by time.
  static Set<_File> _classic(List<_File> files) {
    final order = [...files]
      ..sort((a, b) {
        final byRevision = b.revision.compareTo(a.revision);
        if (byRevision != 0) return byRevision;
        final byTime = b.at.compareTo(a.at);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    final days = <int>{}, weeks = <int>{}, months = <int>{};
    final kept = <_File>{};
    for (final (i, f) in order.indexed) {
      final day = BackupKeeping.dayOf(f.at);
      var stays = i == 0;
      if (days.length < 7 && days.add(day)) stays = true;
      if (weeks.length < 4 && weeks.add(BackupKeeping.weekOf(day))) {
        stays = true;
      }
      if (months.length < 6 && months.add(BackupKeeping.monthOf(f.at))) {
        stays = true;
      }
      if (stays) kept.add(f);
    }
    return kept;
  }
}
