import 'dart:math';

import 'package:core/constants/retention.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:flutter_test/flutter_test.dart';

/// WP4-B3: what the trash promises whatever the phone's clock does, over
/// thousands of made-up months: opened and closed, the day turning with
/// the app open, left closed for days or weeks, the clock set back (a
/// day, a month, years) or on (a day or a few, or far) and put right.
///
/// - Nothing is let go for good before 30 days after it was deleted, on
///   the days the trash believed (the day believed when it was deleted,
///   and the day believed when it was let go), nor, in real days, before
///   30 days less the [TrashClock.step] a clock set on a few days is
///   believed at once (review 122 #2: once 3 days); in real days, that
///   is, for what was deleted with the clock right, and right the last
///   few times the trash looked, and not set back since to a day the
///   trash could not tell was wrong (thousands of them). A clock behind cannot
///   say how long it was behind for, nor can one set back to a day not
///   behind the one believed be told from one that ran on and was put
///   right (review 119): what was deleted then is kept to the days
///   believed, and best effort further ([TrashClock.lift]).
/// - Once the clock is right, the trash empties: on the 31st day opened
///   daily, and within weeks opened once a week (review 122 #3: never).
///
/// The clock set far on is put right before it is seen on three days in a
/// row (else it is believed, as a clock that is right would be), and a
/// clock set on comes back right before it is set on again (a clock that
/// goes ever further on, opening after opening, is believed too).
void main() {
  test('thousands of months of a clock set wrong and put right', () {
    var deleted = 0;
    var sure = 0;
    for (var seed = 0; seed < 1500; seed++) {
      final month = _Month(seed);
      deleted += month.run();
      sure += month.sure;
    }
    expect(deleted, greaterThan(20000));
    expect(sure, greaterThan(deleted ~/ 8));
  });

  test('review 122 #2: the clock set back two months and put right; what '
      'was in the trash stays its 30 days', () {
    final m = _Month.fixed();
    m.open();
    m.delete();
    m.close();
    m.offset = -60;
    m.open();
    m.close();
    m.offset = 0;
    for (var i = 0; i < 40; i++) {
      m.real++;
      m.open();
      m.close();
    }
    m.settled(daily: true);
  });

  test('review 122 #3: opened once a week, the trash still empties', () {
    final m = _Month.fixed();
    m.open();
    m.delete();
    m.close();
    for (var i = 0; i < 20; i++) {
      m.real += 7;
      m.open();
      m.close();
    }
    expect(m.inTrash, isEmpty);
  });
}

/// The day 2026-10-01 plus [day], as the ledger keeps days.
DateTime _dayOf(int day) => DateTime.utc(2026, 10, 1 + day);

final class _Deleted {
  _Deleted(this.id, this.real, this.believed, this.on, {required this.seen});
  final String id;

  /// Whether it was deleted with the clock right, and right each of the
  /// last [TrashClock.window] times the trash looked.
  /// Not since the clock was set back to a day the trash could not see
  /// was wrong: not behind the day it believed.
  bool seen;

  /// The real day it was deleted on.
  final int real;

  /// The day the trash believed then, and the day it was kept as
  /// deleted on.
  final DateTime? believed;
  final DateTime on;
}

final class _Month {
  _Month(this.seed) : _random = Random(seed);
  _Month.fixed() : seed = -1, _random = Random(0);

  final int seed;
  final Random _random;

  /// The real day, and how many days the phone's clock is off by.
  var real = 0;
  var offset = 0;

  /// The different days the trash saw with the clock right since it was
  /// last on: it is set on again only after three of them. And those it
  /// saw with the clock far on: put right before a third.
  final _rightDays = <int>{};
  final _aheadDays = <int>{};

  /// The day the open book last showed: the day turning to the same day
  /// is no new look at the clock.
  DateTime? _shown;

  final clock = TrashClock();
  List<Trashed> _trash = const [];
  Ledger? _ledger;
  final _live = <String, _Deleted>{};
  var _ids = 0;
  var _deleted = 0;

  /// How far off the clock was the last times the trash looked.
  final _looked = <int>[];

  /// How many were deleted with the clock right, and right lately.
  var sure = 0;

  DateTime get phoneDay => _dayOf(real + offset);

  /// What the trash holds now, open or closed.
  Set<String> get inTrash => {
    for (final t in _ledger?.trash.all ?? _trash) t.entry.id,
  };

  int run() {
    final steps = 60 + _random.nextInt(200);
    for (var i = 0; i < steps; i++) {
      final roll = _random.nextDouble();
      if (roll < 0.25) {
        if (_ledger == null) open();
        delete();
      } else if (roll < 0.40) {
        _ledger == null ? open() : close();
      } else if (roll < 0.70) {
        const gaps = [1, 1, 1, 1, 2, 3, 4, 7, 15, 40];
        real += gaps[_random.nextInt(gaps.length)];
        _turned();
      } else if (roll < 0.85) {
        const offs = [0, 0, 0, -1, -3, -40, -400, -3650, 1, 2, 3, 5, 40, 365];
        _set(offs[_random.nextInt(offs.length)]);
        _turned();
      }
    }
    settled(daily: _random.nextBool());
    return _deleted;
  }

  /// Sets the clock [off] days off, as the generator allows: set on only
  /// from right, and once on, only put right.
  void _set(int off) {
    if (offset > 0 && off != 0) return;
    if (offset <= 0 && off > 0 && _rightDays.length < 3) return;
    offset = off;
    _aheadDays.clear();
  }

  /// The trash looks at the day: by opening, or by the day turning with
  /// the app open. A clock far on is put right before its third day.
  void _sees() {
    final believed = clock.seen;
    if (offset < 0 && believed != null && !phoneDay.isBefore(believed)) {
      for (final d in _live.values) {
        d.seen = false;
      }
    }
    _looked.add(offset);
    if (_looked.length > TrashClock.window) _looked.removeAt(0);
    if (offset > TrashClock.step.inDays) {
      _aheadDays.add(real + offset);
      if (_aheadDays.length > 2) {
        offset = 0;
        _aheadDays.clear();
      }
    }
    if (offset > 0) _rightDays.clear();
    if (offset == 0) _rightDays.add(real);
  }

  void _turned() {
    final ledger = _ledger;
    if (ledger == null || phoneDay == _shown) return;
    _sees();
    _shown = phoneDay;
    ledger.checkDay();
    _check();
  }

  void open() {
    if (_ledger != null) return;
    _sees();
    _shown = phoneDay;
    // As SqlLedgerDataSource opens the book: the day the trash goes by,
    // then those deleted before it let go (decodeBook), then the book.
    final from = clock.from(phoneDay);
    _trash = [
      for (final t in _trash)
        if (!t.on.isBefore(from)) t,
    ];
    _check();
    _ledger = Ledger(
      today: phoneDay,
      clock: () => phoneDay,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: _trash,
      trashClock: clock,
    );
    _check();
  }

  void close() {
    final ledger = _ledger;
    if (ledger == null) return;
    _trash = [...ledger.trash.all];
    _ledger = null;
  }

  void delete() {
    final ledger = _ledger!;
    final id = 'e${_ids++}';
    ledger.entryCommands.add(
      Entry(
        id: id,
        date: phoneDay,
        type: EntryType.expense,
        amount: 100,
        account: 'bank',
      ),
    );
    ledger.entryCommands.remove(id);
    final kept = ledger.trash.all.firstWhere((t) => t.entry.id == id);
    final believed = clock.seen;
    final sure = offset == 0 && _looked.every((off) => off == 0);
    _live[id] = _Deleted(id, real, believed, kept.on, seen: sure);
    _deleted++;
    if (sure) this.sure++;
    // Kept as deleted on a day no earlier than the one believed.
    if (believed != null && kept.on.isBefore(believed)) {
      fail('$id kept as deleted ${kept.on}, before $believed: ${_where()}');
    }
  }

  String _where() =>
      'seed $seed, real ${_dayOf(real)}, phone $phoneDay, '
      'believed ${clock.seen}, saw ${clock.saw}';

  /// Whatever left the trash left it no sooner than it may.
  void _check() {
    final there = inTrash;
    for (final d in [..._live.values]) {
      if (there.contains(d.id)) continue;
      _live.remove(d.id);
      final days = real - d.real;
      if (d.seen && days < trashRetentionDays - TrashClock.step.inDays) {
        fail(
          '${d.id} let go $days real days after it was deleted '
          '(on ${d.on}, believed then ${d.believed}): ${_where()}',
        );
      }
      final believed = clock.seen;
      if (d.believed != null &&
          believed != null &&
          believed.difference(d.believed!).inDays <= trashRetentionDays) {
        fail(
          '${d.id} let go ${believed.difference(d.believed!).inDays} '
          'believed days after it was deleted: ${_where()}',
        );
      }
    }
  }

  /// The clock right from now on: opened every day ([daily]) for 45 days
  /// leaves nothing deleted more than 31 days ago, and none goes before
  /// its 31st day; opened once a week for 20 weeks, nothing is left but
  /// what was deleted in the last 60 days.
  void settled({required bool daily}) {
    offset = 0;
    _aheadDays.clear();
    final days = daily ? 45 : 140;
    final end = real + days;
    while (real < end) {
      close();
      real += daily ? 1 : 7;
      open();
      close();
    }
    final left = inTrash;
    for (final d in _live.values) {
      if (!left.contains(d.id)) continue;
      final age = real - d.real;
      // Kept as deleted on a day the clock was on, not believed: kept
      // longer, opened once a week (never the day believed, review 119).
      final on = _dayOf(d.real).isBefore(d.on) && !daily
          ? d.on.difference(_dayOf(d.real)).inDays
          : 0;
      if (age > (daily ? 31 + 3 + 2 : 60 + on)) {
        fail(
          '${d.id} still in the trash $age days after it was deleted: '
          '${_where()}',
        );
      }
    }
  }
}
