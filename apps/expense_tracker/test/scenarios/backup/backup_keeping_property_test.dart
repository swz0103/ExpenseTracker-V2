import 'dart:io';
import 'dart:math';

import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter_test/flutter_test.dart';

/// WP4-B3: what the keeping rules promise, checked after every prune of
/// thousands of made-up histories of one folder: backups written, the
/// book changed, restored to any backup there (once, twice, many times),
/// the clock set on and back, several backups a day, files that cannot be
/// read, a book from before backups carried their history, and two
/// phones writing the same book's backups into one folder (reviews 119
/// and 122).
void main() {
  test('thousands of histories: every prune keeps what it promises', () {
    var prunes = 0;
    for (var seed = 0; seed < 2000; seed++) {
      prunes += _History(seed).run();
    }
    expect(prunes, greaterThan(50000));
  });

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
}

/// Prunes of the made-up histories, for BackupPlanTest.kt to keep alike:
/// each case the lineage named and the index of the one just written,
/// then each backup as handed (`b revision minutes lineage`, `-` for
/// none; minutes since 1970 UTC, all between 11:00 and 13:00 UTC, so the
/// same day in any zone within 11 hours), then the indexes let go, in the
/// order let go.
String _cases() {
  final out = StringBuffer(
    '# WP4-B3: backup_keeping_property_test.dart writes these; '
    'BackupPlanTest.kt keeps them alike.\n',
  );
  var count = 0;
  for (var seed = 0; count < 160; seed++) {
    final history = _History(seed);
    var seen = 0;
    history.onPrune = (before, current, written, gone) {
      final lines = {
        for (final f in before)
          if (f.read) f.lineage else 'unread',
      };
      if (count >= 160 || gone.isEmpty || lines.length < 2) return;
      if (seen++ % 5 != 0) return;
      count++;
      out.writeln(
        'case s${seed}p${history._prunes} ${current ?? '-'} '
        '${before.indexOf(written)}',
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
  return out.toString();
}

/// How many lineages keep at least their newest backup; those after them
/// in order of their newest backup's time may all be let go.
const _mostLines = 8;

/// How many lineages keep days, weeks and months of their own: the book
/// as it is now and the one before it (or another phone's).
const _fullLines = 2;

/// The most backups a folder holds after a prune: those kept for the book
/// as it is now (with those from before backups carried their history)
/// and for one more lineage, by days, weeks and months, the newest of
/// six more, those unread by days, weeks and months, and the one just
/// written.
const _most = 17 + 1 + 17 + (_mostLines - _fullLines) + 17 + 1;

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

  /// Told of each prune: the backups handed, the lineage named, the one
  /// just written and those let go, in the order let go.
  void Function(
    List<_File> before,
    String? current,
    _File written,
    List<_File> gone,
  )?
  onPrune;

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
    final let = _prune(before, phone, file);
    final gone = let.toSet();
    folder.removeWhere(gone.contains);
    _prunes++;
    onPrune?.call(before, phone.lineage, file, let);
    _check(before, folder, phone, file);
  }

  /// The rules under test, as the app's folders use them.
  static List<_File> _prune(List<_File> files, _Phone phone, _File written) =>
      BackupKeeping.beyond(
        [
          for (final f in files)
            (
              item: f,
              revision: f.read ? f.revision : null,
              at: f.at,
              lineage: f.read ? f.lineage : null,
            ),
        ],
        current: phone.lineage,
        kept: (f) => f == written,
      );

  void _check(
    List<_File> before,
    List<_File> after,
    _Phone phone,
    _File written,
  ) {
    String where() =>
        'seed $seed, prune $_prunes, written $written\n'
        'before:\n  ${before.join('\n  ')}\nafter:\n  ${after.join('\n  ')}';
    final kept = after.toSet();
    // 1. The one just written stays.
    if (!kept.contains(written)) fail('written let go: ${where()}');
    // 4. However long the history, the folder holds a bounded number.
    if (after.length > _most) fail('${after.length} kept: ${where()}');
    // 2, 3. Each lineage's newest (the state its book last stood at, one
    // a restore may have left behind) stays: the lineages in order, the
    // book's own first, then by the time of their newest backup.
    final lineages = <String, List<_File>>{};
    for (final f in before) {
      if (f.read && f.lineage != null) {
        (lineages[f.lineage!] ??= []).add(f);
      }
    }
    DateTime newestAt(List<_File> files) =>
        files.map((f) => f.at).reduce((a, b) => a.isAfter(b) ? a : b);
    final ranked = lineages.keys.toList()
      ..sort((a, b) {
        if (a == phone.lineage) return -1;
        if (b == phone.lineage) return 1;
        final byTime = newestAt(lineages[b]!).compareTo(newestAt(lineages[a]!));
        return byTime != 0 ? byTime : a.compareTo(b);
      });
    for (final (rank, lineage) in ranked.indexed) {
      if (rank >= _mostLines) break;
      final files = lineages[lineage]!;
      final top = files.map((f) => f.revision).reduce(max);
      if (!after.any(
        (f) => f.lineage == lineage && f.revision == top && f.read,
      )) {
        fail('newest of $lineage (rank $rank) let go: ${where()}');
      }
      // 5. The book's own and the one before it (or the other phone's)
      // keep every backup the days, weeks and months keep of it alone.
      if (rank < _fullLines) {
        for (final f in _classic(files)) {
          if (!kept.contains(f)) {
            fail('$f of $lineage (rank $rank) let go: ${where()}');
          }
        }
      }
    }
    // Those from before backups carried a lineage, and those unread, keep
    // their newest by time.
    for (final group in [
      [
        for (final f in before)
          if (f.read && f.lineage == null) f,
      ],
      [
        for (final f in before)
          if (!f.read) f,
      ],
    ]) {
      if (group.isEmpty) continue;
      final newest = newestAt(group);
      if (!after.any((f) => group.contains(f) && f.at == newest)) {
        fail('newest of a group by time let go: ${where()}');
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
