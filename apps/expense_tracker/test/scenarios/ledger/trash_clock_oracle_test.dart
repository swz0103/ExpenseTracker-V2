import 'dart:math';

import 'package:core/constants/retention.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/trash_world.dart';

const _minute = Duration(minutes: 1);
const _hour = Duration(hours: 1);
const _day = Duration(days: 1);

/// COR-03, review 137: the trash's count of time under a phone whose
/// clock, starts and app are driven at random ([TrashWorld]), against an
/// oracle that knows only the real time.
///
/// - Safety, whatever happens: an entry is never let go before 30 real
///   days after it was deleted (or came into the book, restored), less
///   [TrashClock.startAllowance] for each start since: of the phone, or
///   of the app where the phone does not tell its uptime. Exactly that
///   bound: 30 starts, each with the clock set a day on, are the least
///   that clear the trash early.
/// - Honest use (the clock right, the app opened daily or weekly, the
///   phone started again now and then): each entry goes at the first look
///   by which 30 days passed, less, for each start between two looks, the
///   time between them beyond what it counts: the time the phone's new
///   start has run, or a day where that is more (review 139 MED-1).
void main() {
  test('safety: thousands of made-up months of a clock set anywhere, '
      'starts, refused writes, restores', () {
    var gone = 0;
    var spent = 0;
    for (var seed = 0; seed < 300; seed++) {
      final w = _wild(seed);
      expect(w.early, isEmpty, reason: 'seed $seed');
      gone += w.letGo.length;
      spent += w.letGo.values.where((g) => g.lived < trashRetention).length;
    }
    // The fuzzer reaches both: entries let go, and some sooner than 30
    // real days by the starts it made.
    expect(gone, greaterThan(1000));
    expect(spent, greaterThan(20));
  });

  test('the bound is exact: 30 starts of the phone, each with the clock '
      'a day on, clear an entry within the hour; 29 do not', () {
    for (final restarts in [29, 30]) {
      final w = TrashWorld()..open();
      final id = w.delete();
      for (var i = 0; i < restarts; i++) {
        w
          ..wait(_minute)
          ..reboot()
          ..offset += _day
          ..open();
      }
      expect(w.keeps(id), restarts < 30);
      expect(w.early, isEmpty);
    }
  });

  test('the bound is exact where the phone does not tell its uptime: '
      '30 starts of the app, each with the clock a day on', () {
    for (final restarts in [29, 30]) {
      final w = TrashWorld()
        ..reboot(told: false)
        ..open();
      final id = w.delete();
      for (var i = 0; i < restarts; i++) {
        w
          ..wait(_minute)
          ..kill()
          ..offset += _day
          ..open();
      }
      expect(w.keeps(id), restarts < 30);
      expect(w.early, isEmpty);
    }
  });

  test('honest use: each entry goes at the first look by which 30 days '
      'passed, less what starts between looks lost', () {
    var checked = 0;
    for (var seed = 0; seed < 200; seed++) {
      final w = _honest(seed);
      checked += _expectGoneOnTime(w, seed);
    }
    expect(checked, greaterThan(2000));
  });

  test('honest use, opened every morning, the phone started again each '
      'week: gone between 30 and 31 days after', () {
    final w = TrashWorld()..open();
    final id = w.delete();
    for (var d = 1; d <= 31; d++) {
      w.wait(_day);
      if (d % 7 == 0) w.reboot();
      w
        ..kill()
        ..open();
      if (d < 30) expect(w.keeps(id), isTrue);
    }
    expect(w.keeps(id), isFalse);
    expect(w.letGo[id]!.lived, const Duration(days: 30));
  });

  test('review 139 MED-1: honest use, opened once a month, the phone '
      'started again a week or more before each opening: the week counted, '
      'not a day', () {
    final w = TrashWorld()..open();
    final id = w.delete();
    var month = 0;
    while (w.keeps(id) && month < 40) {
      // Started again 7, 14, 21, then 7 days before an opening again.
      final before = _day * (7 * (month % 3 + 1));
      month++;
      w
        ..wait(_day * 30 - before)
        ..reboot()
        ..wait(before)
        ..open();
    }
    // A week each month: 5 months (a day each would be 30).
    expect(month, 5);
    expect(w.letGo[id]!.lived, _day * 150);
    expect(w.early, isEmpty);
  });

  test('honest use, opened once a week: gone within 37 days', () {
    final w = TrashWorld()..open();
    final id = w.delete();
    for (var week = 1; week <= 6; week++) {
      w
        ..wait(_day * 7)
        ..kill()
        ..open();
    }
    expect(w.letGo[id]!.lived, const Duration(days: 35));
  });
}

/// A world driven at random for [seed]: the clock set anywhere, the
/// phone and the app started again, writes refused, backups restored.
TrashWorld _wild(int seed) {
  final r = Random(seed);
  final w = TrashWorld(legacy: r.nextInt(4) == 0)..open();
  Duration some(Duration most) =>
      Duration(minutes: r.nextInt(most.inMinutes) + 1);
  for (var step = 0; step < 400; step++) {
    switch (r.nextInt(20)) {
      case 0 || 1 || 2:
        final d = [_minute * 5, _hour * 3, _day * 2, _day * 9][r.nextInt(4)];
        final passed = some(d);
        w.wait(passed, asleep: r.nextBool() ? some(passed) : Duration.zero);
      case 3 || 4:
        // Set on, back, far, a flip: anywhere.
        w.offset = [
          w.offset + some(_day * 3),
          w.offset - some(_day * 3),
          some(_day * 800),
          -some(_day * 800),
          Duration.zero,
        ][r.nextInt(5)];
      case 5:
        // The zone changed: the phone's day, not its time.
        w.back();
      case 6:
        w.reboot(told: r.nextInt(3) > 0);
      case 7 || 8:
        w.kill();
        w.open();
      case 9:
        // Unlocked, or read back: the same run.
        w.open();
      case 10 || 11 || 12:
        w.back();
      case 13 || 14 || 15:
        w.delete();
      case 16:
        w.refuse = r.nextInt(3);
      case 17:
        if (r.nextInt(8) == 0) w.restore();
      case 18:
        if (r.nextInt(4) == 0) w.salvage();
      default:
        w.wait(_day);
        w.back();
    }
  }
  return w;
}

/// A world used as it is meant to be for [seed]: the clock right, the app
/// opened daily or weekly (now and then left open, returned to), entries
/// deleted, the phone started again now and then, its uptime not always
/// told.
TrashWorld _honest(int seed) {
  final r = Random(seed);
  final w = TrashWorld()..open();
  final every = r.nextBool() ? 1 : 7;
  for (var visit = 0; visit < (every == 1 ? 120 : 40); visit++) {
    w.wait(_day * every + Duration(minutes: r.nextInt(180)) - _hour);
    if (r.nextInt(every == 1 ? 10 : 3) == 0) w.reboot(told: r.nextInt(5) > 0);
    if (r.nextBool() || !w.running) {
      w
        ..kill()
        ..open();
    } else {
      w.back();
    }
    for (var i = r.nextInt(3); i > 0; i--) {
      w.delete();
    }
  }
  return w;
}

Duration _min(Duration a, Duration b) => a < b ? a : b;

/// The most a start of the phone between [before] and [now] may count,
/// used honestly (no sleep): where the phone told both, the time its
/// start of [now] has run (review 139 MED-1), or a day where that is less;
/// else a day.
Duration _most(
  ({Duration real, String start, Duration up}) before,
  ({Duration real, String start, Duration up}) now,
) {
  const day = TrashClock.startAllowance;
  if (!before.start.startsWith('boot-') || !now.start.startsWith('boot-')) {
    return day;
  }
  final up = now.up < before.up ? now.up : now.up - before.up;
  return up > day ? up : day;
}

/// Checks each entry [w] deleted went at the first look by which the time
/// counted honestly passed [trashRetention]; how many were checked.
int _expectGoneOnTime(TrashWorld w, int seed) {
  var checked = 0;
  for (final MapEntry(key: id, value: from) in w.stampLook.entries) {
    var counted = Duration.zero;
    int? due;
    for (var i = from + 1; i < w.looks.length; i++) {
      final (before, now) = (w.looks[i - 1], w.looks[i]);
      final passed = now.real - before.real;
      counted += now.start == before.start
          ? passed
          : _min(passed, _most(before, now));
      if (counted >= trashRetention && w.lettingLooks.contains(i)) {
        due = i;
        break;
      }
    }
    expect(w.goneLook[id], due, reason: 'seed $seed $id');
    checked++;
  }
  expect(w.early, isEmpty, reason: 'seed $seed');
  return checked;
}
