// A random walk over one recurring item whose schedule is changed again
// and again (its day, its start, every week, month or year, how many
// apart, its amount), between booking, paying ahead, 略過, 恢復, pausing,
// resuming, deleting a booking and putting it back. After every step the
// book is compared with a plain reference kept beside it, which shares no
// code with the app: which days are booked, which let go, which wait.
// Fixed seeds, 400 walks of 60 steps; tagged `fuzz` as random_books_test.dart
// is, so a quick loop may leave it out.
@Tags(['fuzz'])
library;

import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/recurring/model/recurring_form.dart';
import 'package:flutter_test/flutter_test.dart';

const _walks = int.fromEnvironment('WALKS', defaultValue: 400);
const _steps = 60;

enum _State { waiting, booked, letGo }

/// A schedule, told a day at a time in the plainest way: whether it falls
/// on a day, and which days share a period with it.
class _Schedule {
  _Schedule(Recurring item)
    : start = item.start!,
      day = item.day,
      unit = item.unit,
      every = item.every;

  final DateTime start;
  final int day;
  final RepeatUnit unit;
  final int every;

  bool falls(DateTime d) {
    if (d.isBefore(start)) return false;
    final lastOfMonth = DateTime.utc(d.year, d.month + 1, 0).day;
    switch (unit) {
      case RepeatUnit.day:
        return d.difference(start).inDays % every == 0;
      case RepeatUnit.week:
        return d.difference(start).inDays % (7 * every) == 0;
      case RepeatUnit.month:
        final months = (d.year - start.year) * 12 + d.month - start.month;
        return months % every == 0 && d.day == min(day, lastOfMonth);
      case RepeatUnit.year:
        return d.month == start.month &&
            (d.year - start.year) % every == 0 &&
            d.day == min(start.day, lastOfMonth);
    }
  }

  /// A number each period has alone: 2023-01-01 was a Sunday, the day
  /// weeks start on.
  int period(DateTime d) => switch (unit) {
    RepeatUnit.day => d.difference(DateTime.utc(2023)).inDays,
    RepeatUnit.week => d.difference(DateTime.utc(2023)).inDays ~/ 7,
    RepeatUnit.month => d.year * 12 + d.month,
    RepeatUnit.year => d.year,
  };
}

DateTime _next(DateTime d) => d.add(const Duration(days: 1));

/// What the book must hold: each day that came due, or was paid or let go
/// ahead, and where it stands.
class _Reference {
  _Reference(this.schedule, this.today) : from = today, first = today;

  _Schedule schedule;

  /// The day [schedule] counts from.
  DateTime from;

  /// The day the item was made: nothing is asked for from before its
  /// month.
  final DateTime first;
  DateTime today;
  final days = <DateTime, _State>{};

  /// The days waiting that a change left behind: asked about, never
  /// booked by themselves.
  final asked = <DateTime>{};

  bool counts(DateTime d) => !d.isBefore(from) && schedule.falls(d);

  void come() {
    for (var d = from; !d.isAfter(today); d = _next(d)) {
      if (counts(d)) days.putIfAbsent(d, () => _State.waiting);
    }
  }

  /// The days of [state]; of those waiting, the ones that have come.
  List<DateTime> where(_State state) => [
    for (final MapEntry(:key, :value) in days.entries)
      if (value == state && !(state == _State.waiting && key.isAfter(today)))
        key,
  ]..sort();

  bool waits(DateTime d) => days.containsKey(d)
      ? days[d] == _State.waiting
      : counts(d) && d.isAfter(today);

  /// Every day to pay up to [until], paid or not: what is owed in all.
  List<DateTime> owed(DateTime until) => [
    for (final MapEntry(:key, :value) in days.entries)
      if (value != _State.letGo && (value == _State.booked || waits(key)))
        if (value == _State.booked || !key.isAfter(until)) key,
    for (var d = _next(today); !d.isAfter(until); d = _next(d))
      if (!days.containsKey(d) && waits(d)) d,
  ]..sort();

  /// Takes the days [booked] for those booked, of as many: a payment made
  /// ahead stands for an earlier day once there is one, and the day it was
  /// made for waits instead. What is owed in all does not change.
  void paidAheadFor(List<DateTime> booked) {
    for (final d in {...where(_State.booked), ...booked}) {
      if (booked.contains(d)) {
        days[d] = _State.booked;
        asked.remove(d);
      } else if (!counts(d) || !d.isAfter(today)) {
        days[d] = _State.waiting;
        if (!counts(d)) asked.add(d);
      } else {
        days.remove(d);
      }
    }
  }

  /// The first day to book up to the end of this month.
  DateTime? get pending {
    final waiting = where(_State.waiting);
    if (waiting.isNotEmpty) return waiting.first;
    for (var d = _next(today); d.month == today.month; d = _next(d)) {
      if (waits(d)) return d;
    }
    return null;
  }

  /// The days of the period of [d] that [by] gives, where [counted].
  List<DateTime> ofPeriod(
    _Schedule by,
    DateTime d,
    bool Function(DateTime d) counted,
  ) {
    var at = d;
    while (by.period(at.subtract(const Duration(days: 1))) == by.period(d)) {
      at = at.subtract(const Duration(days: 1));
    }
    return [
      for (; by.period(at) == by.period(d); at = _next(at))
        if (by.falls(at) && counted(at)) at,
    ];
  }

  /// The last day of [by], of this period on, booked or let go.
  DateTime? _lastDone(_Schedule by, bool Function(DateTime d) counted) => [
    for (final d in [...where(_State.booked), ...where(_State.letGo)]..sort())
      if (by.period(d) >= by.period(today) && by.falls(d) && counted(d)) d,
  ].lastOrNull;

  void change(_Schedule to) {
    final before = schedule;
    final since = from;
    bool counted(DateTime d) => !d.isBefore(since) || days.containsKey(d);
    schedule = to;
    if (before.unit != to.unit) {
      // Another rhythm: what came stays, what was to come goes with the
      // old one, and the new one starts today.
      days.removeWhere(
        (d, state) =>
            state == _State.waiting &&
            d.isAfter(today) &&
            !d.isBefore(since) &&
            before.falls(d),
      );
      from = today;
    } else if (_lastDone(before, counted) case final last?) {
      // Done with, or paid ahead, up to there: the period after it.
      var d = last;
      while (before.period(d) == before.period(last)) {
        d = _next(d);
      }
      from = since.isAfter(d) ? since : d;
    } else if (since.isAfter(today)) {
      // Changed already since this period was done with.
      from = since;
    } else {
      from = today;
      final old = ofPeriod(before, today, counted);
      final now = ofPeriod(to, today, (_) => true);
      if (old.isNotEmpty && now.isNotEmpty) {
        // This period's day moves, even to one gone by: booked or let go
        // as a day of an earlier schedule, it is done with.
        old.forEach(days.remove);
        for (final d in now) {
          final month = DateTime.utc(first.year, first.month);
          if (d.isBefore(today) && !d.isBefore(month)) {
            days.putIfAbsent(d, () => _State.waiting);
          }
        }
      }
    }
    // A day both schedules give is asked for once, and as any other.
    bool again(DateTime d) => !d.isBefore(from) && to.falls(d);
    days.removeWhere((d, state) => state == _State.waiting && again(d));
    asked
      ..clear()
      ..addAll([
        for (final MapEntry(:key, :value) in days.entries)
          if (value == _State.waiting) key,
      ]);
    come();
  }
}

void main() {
  test('whatever its schedule is changed to, no period is lost and none '
      'booked twice', () {
    final failures = <String>[];
    final done = <String, int>{};
    for (var seed = 0; seed < _walks; seed++) {
      final failure = _walk(seed, done);
      if (failure != null) failures.add(failure);
    }
    expect(
      failures.take(2),
      isEmpty,
      reason: '${failures.length} of $_walks walks',
    );
    // Every kind of step was taken, one in four walks at least.
    for (final step in _kinds) {
      expect(
        done[step] ?? 0,
        greaterThan(_walks ~/ 4),
        reason: '$step of $done',
      );
    }
  });
}

const _kinds = [
  'bookDue',
  'answer',
  'confirm',
  'skip',
  'unskip',
  'pause',
  'resume',
  'delete',
  'restore',
  'day',
  'start',
  'rhythm',
  'amount',
];

/// One walk; what differed from the reference, null when nothing did.
String? _walk(int seed, Map<String, int> done) {
  final rnd = Random(seed);
  var now = DateTime.utc(2025, 1 + rnd.nextInt(12), 1 + rnd.nextInt(28));
  final ledger = Ledger(
    today: now,
    clock: () => now,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 90000000)],
    categories: [Category('居家', 'home', 0xFF5B8DB0)],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );
  final commands = ledger.recurringCommands;
  Recurring item() => ledger.recurring.all.single;
  final log = <String>[];
  String on(DateTime d) => '$d'.substring(0, 10);

  final made = RecurringForm(ledger)
    ..name = '房租'
    ..account = 'bank'
    ..category = '居家'
    ..amount = 500
    ..auto = rnd.nextBool()
    ..unit = RepeatUnit.values[1 + rnd.nextInt(2)];
  made.save();
  commands.confirm(item());
  final want = _Reference(_Schedule(item()), now)..days[now] = _State.booked;
  log.add('${on(now)} made ${item().unit.name} auto=${item().auto}');
  // The deleted bookings that may come back: the day each stood for, and
  // when it went.
  final deleted = <({Entry entry, DateTime day, DateTime gone})>[];

  final brought = <DateTime>{};
  // Whether a booking stood for another day than its own at the last step.
  var offDay = false;
  for (var step = 0; step < _steps; step++) {
    // Now and then more than one step is taken the same day.
    if (rnd.nextInt(4) > 0) {
      now = now.add(
        Duration(
          days: 1 + rnd.nextInt(item().unit == RepeatUnit.week ? 6 : 15),
        ),
      );
    }
    ledger.checkDay();
    want
      ..today = now
      ..come();
    final kind = _kinds[rnd.nextInt(_kinds.length)];
    void took(String what) {
      done[kind] = (done[kind] ?? 0) + 1;
      log.add('${on(now)} $kind $what');
    }

    final paused = !item().active;
    switch (kind) {
      case 'bookDue' || 'answer' when item().auto && !paused:
        final waiting = want.where(_State.waiting);
        final due = commands.bookDue();
        // A day brought back from before a change may be asked about or
        // booked at once: the person asked for it.
        final one =
            waiting.length == 1 &&
            (brought.contains(waiting.single)
                ? due.booked == 1
                : !want.asked.contains(waiting.single));
        if (due.booked != (one ? 1 : 0)) {
          log.add('${on(now)} bookDue booked ${due.booked}');
          return _told(seed, log, 'waiting ${waiting.map(on)}');
        }
        if (one) want.days[waiting.single] = _State.booked;
        if (kind == 'answer' && due.held.isNotEmpty) {
          final held = due.held.single;
          final book = rnd.nextBool();
          if (book) {
            commands.bookDays(held.item, held.days);
          } else {
            commands.skipAll(held.item, held.days);
          }
          for (final d in waiting) {
            want.days[d] = book ? _State.booked : _State.letGo;
          }
          took('${book ? 'book' : 'skip'} ${held.days.map(on)}');
        } else if (kind == 'bookDue') {
          took('${due.booked}');
        }
      case 'confirm' when !paused:
        final day = want.pending;
        if (commands.confirm(item()) != (day != null)) {
          return _told(seed, log, 'confirm, pending $day');
        }
        if (day != null) {
          want.days[day] = _State.booked;
          took(on(day));
        }
      case 'skip' when !paused:
        if (want.pending case final day?) {
          commands.skip(item(), day);
          want.days[day] = _State.letGo;
          took(on(day));
        }
      case 'unskip':
        final gone = [
          for (final d in want.where(_State.letGo))
            if (!d.isAfter(now)) d,
        ];
        if (gone.isEmpty) continue;
        final day = gone[rnd.nextInt(gone.length)];
        commands.unskip(item(), day);
        want.days[day] = _State.waiting;
        brought.add(day);
        took(on(day));
      case 'pause' when !paused:
        commands.saveRecurring(item().copyWith(active: false));
        took('');
      // One with no booking left starts over as it is resumed
      // (first_month_test.dart): not what is walked here.
      case 'pause' || 'resume'
          when paused && want.where(_State.booked).isNotEmpty:
        commands.resume(item());
        for (final d in want.where(_State.waiting)) {
          if (d.isBefore(now)) want.days[d] = _State.letGo;
        }
        took('');
      case 'delete':
        final settled = ledger.recurringService.settled(item());
        final booked = [
          for (final e in ledger.entries.all)
            if (settled.containsKey(e.id)) e,
        ];
        if (booked.isEmpty) continue;
        final e = booked[rnd.nextInt(booked.length)];
        final day = settled[e.id]!;
        ledger.entryCommands.remove(e.id);
        want.days[day] = _State.letGo;
        deleted.add((entry: e, day: day, gone: now));
        took('${on(e.date)} for ${on(day)}');
      case 'restore':
        if (deleted.isEmpty) continue;
        final (entry: e, :day, :gone) = deleted.removeLast();
        // Out of the trash by then, or its day booked again since.
        if (now.difference(gone).inDays > 20 ||
            want.days[day] != _State.letGo) {
          continue;
        }
        ledger.entryCommands.restore(e);
        want.days[day] = _State.booked;
        took('${on(e.date)} for ${on(day)}');
      case 'day' || 'start' || 'rhythm' || 'amount':
        final form = RecurringForm(ledger, old: item());
        switch (kind) {
          case 'day' when form.unit == RepeatUnit.month:
            form.setDayOfMonth(1 + rnd.nextInt(31));
          case 'day' when form.unit == RepeatUnit.week:
            form.setWeekday(1 + rnd.nextInt(7));
          case 'day' when form.unit == RepeatUnit.year:
            form.setMonthOfYear(1 + rnd.nextInt(12));
          case 'start':
            form.start = now.add(Duration(days: rnd.nextInt(60) - 20));
          case 'rhythm':
            form.unit = switch (rnd.nextInt(8)) {
              0 => RepeatUnit.day,
              1 => RepeatUnit.year,
              < 5 => RepeatUnit.week,
              _ => RepeatUnit.month,
            };
            form.every = form.unit == RepeatUnit.day
                ? 5 + rnd.nextInt(9)
                : 1 + rnd.nextInt(3);
          case 'amount':
            form.amount = 500 + rnd.nextInt(500);
        }
        final before = item();
        if (!form.save()) return _told(seed, log, '$kind refused');
        final after = item();
        if ((before.start, before.day, before.unit, before.every) !=
            (after.start, after.day, after.unit, after.every)) {
          want.change(_Schedule(after));
        }
        took(
          '${after.unit.name} x${after.every} day ${after.day} '
          'from ${on(after.start!)}',
        );
    }

    final service = ledger.recurringService;
    final at = item();
    // Read as running: a paused one's days wait until it is resumed.
    final running = at.copyWith(active: true);
    List<DateTime> waiting(DateTime until) =>
        service.unpostedDates(running, from: DateTime.utc(1), to: until);
    final booked = service.settled(at).values.toList()..sort();
    final off = service
        .bookedDays(at)
        .entries
        .any((e) => e.value.date != e.key);
    final until = DateTime.utc(now.year, now.month + 2, 0);
    final owed = [...booked, ...waiting(until)]..sort();
    final same =
        booked.length == want.where(_State.booked).length &&
        '$owed' == '${want.owed(until)}';
    if (same && (off || offDay)) want.paidAheadFor(booked);
    offDay = off;
    final letGo = at.skipped.toList()..sort();
    final odd = service.unmatched(at);
    if (!same ||
        '$booked' != '${want.where(_State.booked)}' ||
        '${waiting(now)}' != '${want.where(_State.waiting)}' ||
        '$letGo' != '${want.where(_State.letGo)}' ||
        odd.isNotEmpty) {
      String told(Iterable<DateTime> days) => days.map(on).join(' ');
      return _told(
        seed,
        log,
        'booked ${told(booked)}\n'
        '  want ${told(want.where(_State.booked))}\n'
        '  owed ${told(owed)}\n  want ${told(want.owed(until))}\n'
        '  waiting ${told(waiting(now))}\n'
        '  want ${told(want.where(_State.waiting))}\n'
        '  let go ${told(letGo)}\n'
        '  want ${told(want.where(_State.letGo))}\n'
        '  settling nothing ${told([for (final e in odd) e.date])}',
      );
    }
  }
  return null;
}

String _told(int seed, List<String> log, String what) =>
    'seed $seed: $what\n  ${log.join('\n  ')}';
