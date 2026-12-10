import 'dart:math';

import 'package:core/constants/retention.dart';
import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/repositories/trash_repository.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:expense_tracker/src/core/ledger/trash_redating.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review 130: the trash under a phone clock that misbehaves on purpose,
/// as review 130's own fuzzer drove it (`trash.dart`, `trash_repro_*`),
/// with its oracle, which knows the real day and nothing of how the trash
/// decides: the book opened (the day the trash goes by, those before it
/// let go, then the trash redated), the day turning with the app open
/// (the day, redated, let go), entries deleted on [TrashClock.deletedOn].
///
/// - P1: a clock never ahead lets nothing go before 30 real days after
///   it was deleted, less how far behind the clock was then.
/// - P2: a clock ahead on at most two looks, the same, less the few days
///   a clock set on is believed at once ([TrashClock.step]).
/// - P3: once the clock is right for good, all goes in time; with a
///   clock believed far on for long, all deleted since it was put right.
/// - P4: the day believed comes back to the right one.
/// - Flips between a day far on and the right one, in one run or over
///   runs, and a clock lost for 100 days then set back after a deletion
///   with the clock right (review 130 #1, #2), and a clock set on a few
///   days at a time within minutes (#5).
void main() {
  for (final mode in _Mode.values) {
    test('${mode.name}: 400 made-up years of a clock set wrong', () {
      final found = <String>[];
      for (var seed = 0; seed < 400; seed++) {
        found.addAll(_World(seed, mode).run());
        if (found.length > 3) break;
      }
      expect(found, isEmpty);
    });
  }

  test('review 130 #1: the clock flipping between a year on and right '
      'five times one evening lets nothing go early, and what is deleted '
      'next goes in its time', () {
    final w = _World.fixed();
    for (var d = 0; d < 40; d++) {
      w.look(d, d, delete: d == 35 ? 'Y' : null);
    }
    // The same evening, without the app starting again, and over five
    // starts of it.
    for (final day in [405, 40, 405, 40, 405]) {
      w.look(40, day, hours: 0);
    }
    for (final day in [405, 40, 405, 40, 405]) {
      w.restart();
      w.look(40, day, hours: 0);
    }
    w.restart();
    w.look(41, 41, delete: 'Z');
    expect(w.keeps('Y'), isTrue, reason: 'deleted 6 days ago');
    for (var d = 42; d <= 65; d++) {
      w.look(d, d);
    }
    expect(w.keeps('Y'), isTrue, reason: 'deleted 30 days ago');
    w.look(66, 66);
    expect(w.keeps('Y'), isFalse);
    for (var d = 67; d <= 71; d++) {
      w.look(d, d);
    }
    expect(w.keeps('Z'), isTrue, reason: 'deleted 30 days ago');
    w.look(72, 72);
    expect(w.keeps('Z'), isFalse, reason: 'not a year on');
  });

  test('review 130 #1: flipping between a year on and right across '
      'starts on three days never believes the year on', () {
    final w = _World.fixed();
    for (var d = 0; d < 40; d++) {
      w.look(d, d, delete: d == 35 ? 'Y' : null);
    }
    for (var d = 40; d < 44; d++) {
      for (final day in [d + 365, d, d + 365]) {
        w.restart();
        w.look(d, day, hours: 0);
      }
    }
    expect(w.keeps('Y'), isTrue);
    expect(w.clock.seen, _day(43));
  });

  test('review 130 #2: a clock lost for 100 days, then right for a '
      'deletion, then set back: the deletion stays its 30 days', () {
    final w = _World.fixed();
    for (var d = 0; d < 100; d++) {
      w.look(d, d);
    }
    for (var d = 100; d < 200; d++) {
      w.look(d, d - 100);
    }
    w.look(200, 200);
    w.look(201, 201, delete: 'X');
    for (var d = 202; d < 207; d++) {
      w.look(d, d - 99);
    }
    for (var d = 207; d < 231; d++) {
      w.look(d, d);
    }
    expect(w.keeps('X'), isTrue, reason: '30 days after 201');
    for (var d = 231; d < 260; d++) {
      w.look(d, d);
    }
    expect(w.keeps('X'), isFalse);
  });

  test('review 130 #2: opened once a week, the clock set back near two '
      'weeks for five days: the deletion stays its 30 days', () {
    final w = _World.fixed();
    for (var d = 0; d <= 70; d += 7) {
      w.restart();
      w.look(d, d);
    }
    w.restart();
    w.look(71, 71, delete: 'X');
    for (var d = 72; d < 77; d++) {
      w.restart();
      w.look(d, d - 12);
    }
    for (var d = 77; d < 101; d++) {
      w.restart();
      w.look(d, d);
    }
    expect(w.keeps('X'), isTrue);
  });

  test('review 130 #5: the clock set on three days at a time, ten times '
      'within minutes, lets nothing go', () {
    final w = _World.fixed();
    for (var d = 0; d < 40; d++) {
      w.look(d, d, delete: d == 35 ? 'Y' : null);
    }
    for (var k = 1; k <= 10; k++) {
      w.look(40, 40 + 3 * k, hours: 0);
    }
    expect(w.keeps('Y'), isTrue);
    expect(w.clock.seen!.isAfter(_day(43)), isFalse);
    // Put right: the trash still goes, by the right day.
    for (var d = 41; d < 70; d++) {
      w.look(d, d);
    }
    expect(w.keeps('Y'), isFalse);
  });

  test('review 130 #5: restored, the first look a year on lets nothing '
      'go; three days so are believed, as a right clock would be', () {
    final w = _World.fixed()
      ..delete('R', real: 0, on: _day(0))
      ..restart(fresh: true);
    w.look(10, 375);
    expect(w.keeps('R'), isTrue);
    w.restart();
    w.look(10, 375);
    expect(w.keeps('R'), isTrue);
    expect(w.clock.seen, isNull);
  });
}

/// Day [n] from 2026-01-01.
DateTime _day(int n) => DateTime.utc(2026).add(Duration(days: n));
int _n(DateTime day) => day.difference(DateTime.utc(2026)).inDays;

enum _Mode { behind, spikes, any }

final class _Gone {
  _Gone(this.id, this.real, this.lag, {this.ahead = 0, this.believed = 0});
  final String id;
  final int real;

  /// The day the trash believed as it was deleted.
  final int believed;

  /// How far behind, or on, the clock was as it was deleted.
  final int lag;
  final int ahead;
}

/// One book: its trash, its clock as kept between runs, and what each
/// entry deleted was, in real days.
final class _World {
  _World(this.seed, this.mode) : _random = Random(seed);
  _World.fixed() : seed = -1, mode = _Mode.any, _random = Random(0);

  final int seed;
  final _Mode mode;
  final Random _random;

  final trash = TrashRepository();
  DateTime? _seen;
  List<DateTime> _saw = const [];
  DateTime? _liftFrom;
  DateTime? _liftTo;
  late TrashClock clock = _open();
  var _running = Duration.zero;
  final _deleted = <String, _Gone>{};
  final found = <String>[];
  var _ids = 0;

  TrashClock _open() => TrashClock(
    seen: _seen,
    saw: _saw,
    liftFrom: _liftFrom,
    liftTo: _liftTo,
    running: () => _running,
    keep: (seen, saw, liftFrom, liftTo) {
      _seen = seen;
      _saw = saw;
      _liftFrom = liftFrom;
      _liftTo = liftTo;
    },
  );

  /// The app starts again: a new run of the clock, as kept; [fresh], a
  /// book restored, which keeps none.
  void restart({bool fresh = false}) {
    if (fresh) {
      _seen = null;
      _saw = const [];
      _liftFrom = null;
      _liftTo = null;
    }
    _running = Duration.zero;
    _opened = false;
    clock = _open();
  }

  var _opened = false;

  void _redate() =>
      redateTrash(clock, trash, keep: (batch) {}, whenKept: (done) => done());

  void _letGo(DateTime from, int real) {
    final gone = [
      for (final t in trash.all)
        if (t.on.isBefore(from)) t,
    ];
    trash.removeAll(gone);
    for (final t in gone) {
      final d = _deleted.remove(t.entry.id)!;
      // A clock set on a few days is believed at once ([TrashClock.step]);
      // one on for three different days is, as a right one would be (in
      // [_Mode.any] only P3 is asked).
      final slack = switch (mode) {
        _Mode.behind => 0,
        _Mode.spikes => TrashClock.step.inDays,
        _Mode.any => trashRetentionDays,
      };
      if (real - d.real < trashRetentionDays - d.lag - slack) {
        found.add(
          'seed $seed ($mode): ${d.id} deleted real ${d.real} (clock '
          '${d.lag} behind) let go real $real, ${real - d.real} days on',
        );
      }
    }
  }

  /// The trash looks at [phone], the real day being [real]: the book
  /// opened, the first look of a run, or the day turning with it open,
  /// [hours] of running since the last look; [delete] then deleted.
  void look(int real, int phone, {String? delete, int hours = 8}) {
    final today = _day(phone);
    if (!_opened) {
      _opened = true;
      final from = clock.from(today);
      _letGo(from, real);
      _redate();
    } else {
      _running += Duration(hours: hours);
      final from = clock.from(today);
      _redate();
      _letGo(from, real);
    }
    if (delete != null) {
      this.delete(delete, real: real, on: clock.deletedOn(today));
      _deleted[delete] = _Gone(
        delete,
        real,
        max(0, real - phone),
        ahead: max(0, phone - real),
        believed: clock.seen == null ? 0 : _n(clock.seen!),
      );
    }
  }

  void delete(String id, {required int real, required DateTime on}) {
    trash.put(Trashed(_entry(id), on));
    _deleted[id] = _Gone(id, real, 0);
  }

  bool keeps(String id) => trash.all.any((t) => t.entry.id == id);

  static Entry _entry(String id) => Entry(
    id: id,
    date: DateTime.utc(2026),
    type: EntryType.expense,
    amount: 1,
    account: 'bank',
  );

  /// Review 130's fuzzer: a year or so of a clock set back (a few days,
  /// or a year), on (in [_Mode.spikes] on at most two looks; never in
  /// [_Mode.behind]) and right; the book opened every day or every few,
  /// once to three times; the last 120 days right.
  List<String> run() {
    final days = 200 + _random.nextInt(400);
    final gap = 1 + _random.nextInt(_random.nextBool() ? 2 : 10);
    var offset = 0;
    var aheadLooks = 0;
    var rightFrom = 0;
    var next = 0;
    for (var real = 0; real < days; real++) {
      final roll = _random.nextDouble();
      if (real > days - 120) {
        if (offset != 0) {
          offset = 0;
          rightFrom = real;
        }
      } else if (roll < 0.03) {
        offset = -(1 + _random.nextInt(_random.nextBool() ? 5 : 400));
        rightFrom = 1 << 30;
      } else if (roll < 0.05 && mode != _Mode.behind) {
        offset = 1 + _random.nextInt(_random.nextBool() ? 4 : 400);
        rightFrom = 1 << 30;
      } else if (roll < 0.15 && offset != 0) {
        offset = 0;
        rightFrom = real;
      }
      if (real < next) continue;
      next = real + 1 + _random.nextInt(gap);
      final looks = 1 + _random.nextInt(3);
      for (var o = 0; o < looks; o++) {
        var off = offset;
        if (mode == _Mode.spikes && off > 0) {
          if (aheadLooks >= 2) {
            off = 0;
          } else {
            aheadLooks++;
          }
        }
        if (_random.nextInt(3) == 0) restart();
        final deletes = _random.nextInt(3);
        look(real, real + off, hours: 1 + _random.nextInt(12));
        for (var k = 0; k < deletes; k++) {
          final id = 'e${_ids++}';
          final today = _day(real + off);
          delete(id, real: real, on: clock.deletedOn(today));
          _deleted[id] = _Gone(
            id,
            real,
            max(0, -off),
            ahead: max(0, off),
            believed: clock.seen == null ? 0 : _n(clock.seen!),
          );
        }
      }
    }
    // P3: the clock right for the last 120 days, all deleted long enough
    // ago is gone: from the day it was deleted on, or the day the clock
    // said then when on, or the day the trash believed then when the
    // clock was behind it (an entry is never kept as deleted on a day
    // before that, review 130 #2), or the day the clock was put right.
    // A clock believed far on for long (in [_Mode.any]) keeps what it
    // lifted to its days until the real day reaches them; what is deleted
    // once it is put right goes in time.
    for (final t in trash.all) {
      final d = _deleted[t.entry.id]!;
      if (mode == _Mode.any && d.real < rightFrom + 2 * gap + 3) continue;
      final late =
          days - 1 - [d.real + d.ahead, d.believed, rightFrom].reduce(max);
      if (late > 30 + 30 + 2 * gap) {
        found.add(
          'seed $seed ($mode): ${d.id} deleted real ${d.real} on '
          '${_n(t.on)} still kept at real ${days - 1}, clock right since '
          '$rightFrom, opened every $gap',
        );
      }
    }
    // P4: the day believed comes back to the right one (review 130 #5).
    final seen = clock.seen;
    if (seen != null && _n(seen) > days - 1 + TrashClock.step.inDays) {
      found.add(
        'seed $seed ($mode): believes ${_n(seen)} at real ${days - 1}, '
        'the clock right since $rightFrom',
      );
    }
    return found;
  }
}
