import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/constants/retention.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/trash_clock_kept.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

const _minute = Duration(minutes: 1);
const _day = Duration(days: 1);

/// COR-03, review 137: the trash counts the time that passed, never what
/// the phone's clock says.
void main() {
  final oct20 = DateTime.utc(2026, 10, 20, 9);
  TrashLook look(
    Duration wall, {
    int boot = 1,
    Duration? up,
    bool told = true,
  }) => (wall: oct20.add(wall), boot: boot, up: up ?? wall, told: told);

  group('credit', () {
    test('in one start of the phone: the lesser of the clock and the '
        'uptime', () {
      final last = look(Duration.zero, up: _day);
      // The clock set a year on, an hour later: an hour.
      expect(
        TrashClock.credit(last, look(_day * 365, up: _day + _minute * 60)),
        _minute * 60,
      );
      // The clock right: what passed.
      expect(TrashClock.credit(last, look(_day * 2, up: _day * 3)), _day * 2);
      // The clock behind what passed (set back meanwhile): the clock's.
      expect(TrashClock.credit(last, look(_day, up: _day * 3)), _day);
    });

    test('a clock set back adds nothing', () {
      final last = look(_day * 10, up: _day);
      expect(
        TrashClock.credit(last, look(_day * 9, up: _day * 2)),
        Duration.zero,
      );
      expect(
        TrashClock.credit(last, look(_day * 10, up: _day * 2)),
        Duration.zero,
      );
    });

    test("the app's run standing in for the phone's start: at most a day", () {
      final last = look(Duration.zero, up: _day * 50, told: false);
      for (final now in [
        look(_day * 365, boot: 2, up: _day * 80, told: false),
        look(_day * 365, up: _day, told: false),
        look(_day * 365, boot: 2, up: _day * 80),
      ]) {
        expect(TrashClock.credit(last, now), TrashClock.startAllowance);
      }
      expect(
        TrashClock.credit(last, look(_minute * 30, boot: 2, up: _day)),
        _minute * 30,
      );
    });

    test('review 139 MED-1: the phone started again since the last look, '
        'both told: the uptime now, or a day where that is less', () {
      // A month between looks, the phone started again a week ago.
      final last = look(Duration.zero, boot: 4, up: _day * 20);
      expect(
        TrashClock.credit(last, look(_day * 30, boot: 5, up: _day * 7)),
        _day * 7,
      );
      // Its count of starts unchanged, as some phones keep it: the same.
      expect(
        TrashClock.credit(last, look(_day * 30, boot: 4, up: _day * 7)),
        _day * 7,
      );
      // Started again an hour ago: a day.
      expect(
        TrashClock.credit(last, look(_day * 30, boot: 5, up: _minute * 60)),
        TrashClock.startAllowance,
      );
      // Never more than the clock moved on.
      expect(
        TrashClock.credit(last, look(_day * 3, boot: 5, up: _day * 7)),
        _day * 3,
      );
    });

    test('review 139 MED-1: another start, by its name only, the uptime '
        'grown (the count of starts changed, the phone not started again): '
        'as far as the uptime grew, or a day', () {
      final last = look(Duration.zero, boot: 4, up: _day * 99);
      expect(
        TrashClock.credit(last, look(_day * 365, boot: 5, up: _day * 100)),
        TrashClock.startAllowance,
      );
      expect(
        TrashClock.credit(last, look(_day * 365, boot: 5, up: _day * 109)),
        _day * 10,
      );
    });

    test("review 139 LOW-3: a look of the app's run and one of the phone "
        'are never one start, whatever their numbers', () {
      final run = bootNumber('run-1');
      final last = look(Duration.zero, boot: run, up: _minute, told: false);
      expect(
        TrashClock.credit(last, look(_day * 365, boot: run, up: _day * 40)),
        TrashClock.startAllowance,
      );
    });

    test('no look before: nothing', () {
      expect(TrashClock.credit(null, look(_day * 365)), Duration.zero);
    });
  });

  group('stamps', () {
    test('review 140 R140-8: a stamp is not kept on its own (the entry\'s '
        'write keeps the count); a look is', () {
      var now = look(_day);
      final kept = <Duration>[];
      final clock = TrashClock(
        id: 7,
        look: () => now,
        keep: (c) => kept.add(c.elapsed),
      )..observe();
      expect(kept, [Duration.zero]);
      now = look(_day * 2);
      expect(clock.stamp(), (clock: 7, at: _day));
      expect(kept, [Duration.zero]);
      now = look(_day * 3);
      clock.observe();
      expect(kept, [Duration.zero, _day * 2]);
    });

    test('an entry goes once 30 days were counted after its stamp; the '
        'days left rounded up', () {
      var now = look(Duration.zero);
      final clock = TrashClock(id: 7, look: () => now);
      final stamp = clock.stamp();
      expect(stamp, (clock: 7, at: Duration.zero));
      expect(clock.daysLeft(stamp), trashRetentionDays);
      now = look(_day * 29 + _minute);
      clock.observe();
      expect(clock.letsGo(stamp), isFalse);
      expect(clock.daysLeft(stamp), 1);
      now = look(_day * 30);
      clock.observe();
      expect(clock.letsGo(stamp), isTrue);
      expect(clock.daysLeft(stamp), 0);
    });

    test('review 139 LOW-4: one of another count, or none, is never let '
        'go by this one (stamped anew as the book opens)', () {
      var now = look(Duration.zero);
      final clock = TrashClock(id: 7, look: () => now)..observe();
      now = look(_day * 40);
      clock.observe();
      expect(clock.ageOf(null), Duration.zero);
      expect(clock.letsGo(null), isFalse);
      expect(clock.daysLeft(null), trashRetentionDays);
      expect(clock.ageOf((clock: 8, at: _day * 400)), Duration.zero);
      expect(clock.letsGo((clock: 8, at: Duration.zero)), isFalse);
      // One ahead of the count (kept, the count not): none yet.
      expect(clock.ageOf((clock: 7, at: _day * 41)), Duration.zero);
    });

    test('a count is named at random, never 0', () {
      final ids = {for (var i = 0; i < 50; i++) TrashClock.newId()};
      expect(ids.length, greaterThan(45));
      expect(ids.every((id) => id > 0 && id < 1 << 31), isTrue);
    });
  });

  group('kept as meta', () {
    test('review 139 LOW-3: whether the phone told the last look is kept, '
        'in the start\'s own key (review 142 LOW-1)', () {
      for (final told in [true, false]) {
        final now = look(_day, boot: 3, told: told);
        final clock = TrashClock(id: 42, look: () => now)..observe();
        final meta = trashClockMeta(clock);
        expect(meta[trashLookBootKey], told ? -4 : 3);
        // The key a version before read: never said told.
        expect(meta[trashLookToldKey], 0);
        final back = trashClockOf((k) => meta[k], look: () => now);
        expect(back.last, now);
      }
    });

    test('review 142 LOW-1: a told key left by another version is never '
        'read; a start kept as a number alone is not told', () {
      final t0 = DateTime.utc(2026, 12);
      final meta = {
        trashClockKey: 7,
        trashElapsedKey: 0,
        trashLookWallKey: t0.millisecondsSinceEpoch,
        trashLookBootKey: bootNumber('run-42'),
        trashLookUpKey: 5000,
        trashLookToldKey: 1,
      };
      final c = trashClockOf(
        (k) => meta[k],
        look: () => (
          wall: t0.add(_day * 365),
          boot: bootNumber('boot-9'),
          up: _day * 60,
          told: true,
        ),
      )..observe();
      expect(c.elapsed, _day);
    });

    test('read back as kept, the old keys ignored', () {
      var now = look(_day, boot: 3);
      final clock = TrashClock(id: 42, look: () => now)..observe();
      now = look(_day * 2, boot: 3);
      clock.observe();
      final meta = {...trashClockMeta(clock), 'trashSeen': 20000};
      final back = trashClockOf((k) => meta[k], look: () => now);
      expect(back.id, 42);
      expect(back.elapsed, _day);
      expect(back.last, clock.last);
      expect(
        trashClockKeys,
        containsAll(meta.keys.toSet()..remove('trashSeen')),
      );
    });

    test('none kept: a new count, which counts from its first look', () {
      final now = look(Duration.zero);
      final clock = trashClockOf(
        (k) => k == 'trashSeen' ? 1 : null,
        look: () => now,
      );
      expect(clock.id, greaterThan(0));
      expect(clock.last, isNull);
      expect(clock.observe(), Duration.zero);
    });
  });

  group('kept with the book', _keptWithTheBook);

  test('review 142: the phone\'s clock looks at the uptime through one hook, '
      'still until the app gives the phone\'s', () async {
    final look = trashLookOf(const SystemClock());
    expect((look().boot, look().up, look().told), (0, Duration.zero, false));
    var refreshed = 0;
    TrashUptime.phone = _Phone(() => refreshed++);
    addTearDown(() => TrashUptime.phone = PhoneUptime.still);
    await TrashUptime.phone.refresh();
    expect(refreshed, 1);
    expect(
      (look().boot, look().up, look().told),
      (bootNumber('boot-3'), _day, true),
    );
  });
}

final class _Phone implements PhoneUptime {
  _Phone(this._refreshed);

  final void Function() _refreshed;

  @override
  Future<void> refresh() async => _refreshed();

  @override
  ({String boot, Duration up, bool told}) now() =>
      (boot: 'boot-3', up: _day, told: true);
}

void _keptWithTheBook() {
  late Directory directory;
  late EncryptedDatabase store;
  final key = StorageKey.random();
  final start = DateTime.utc(2026, 10, 20, 9);
  // The phone: its clock, its start and uptime.
  var wall = start;
  var boot = 1;
  var up = _day;
  void pass(Duration d) {
    wall = wall.add(d);
    up += d;
  }

  SqlLedgerDataSource source() =>
      SqlLedgerDataSource(store, clock: FixedClock(UtcInstant(wall)));

  setUp(() {
    TrashUptime.look = () => (wall: wall, boot: boot, up: up, told: true);
    addTearDown(() => TrashUptime.look = null);
    directory = Directory.systemTemp.createTempSync('trash-count-');
    store = EncryptedDatabase.open(File('${directory.path}/l.db'), key);
    (wall, boot, up) = (start, 1, _day);
  });

  tearDown(() {
    store.close();
    directory.deleteSync(recursive: true);
  });

  Future<String> deleteOne(Ledger ledger) async {
    final entry = Entry(
      id: ledger.newId(),
      date: DateTime.utc(2026, 10, 2),
      type: EntryType.expense,
      amount: 50,
      account: ledger.accounts.all.first.id,
      category: '飲食日常',
    );
    ledger.entryCommands
      ..add(entry)
      ..remove(entry.id);
    await ledger.settled;
    return entry.id;
  }

  test(
    'an entry deleted is kept with its stamp, and the count with it',
    () async {
      final ledger = await source().load();
      pass(_day);
      final id = await deleteOne(ledger);
      final row = jsonDecode(store.row('trash', id)!.body) as Map;
      expect(row['clock'], store.meta(trashClockKey));
      // Kept in the entry's own write, as stamped (COR-03, R140-8).
      expect(store.meta(trashElapsedKey), row['at']);
      expect(ledger.trashDaysLeft(ledger.trash.all.single), 30);
    },
  );

  test('an entry deleted in a change written on a worker is kept with its '
      'stamp, and the count in the same write', () async {
    final ledger = await SqlLedgerDataSource(
      store,
      clock: FixedClock(UtcInstant(wall)),
      writeApartFrom: 1,
    ).load();
    pass(_day);
    final id = await deleteOne(ledger);
    final row = jsonDecode(store.row('trash', id)!.body) as Map;
    expect(row['clock'], store.meta(trashClockKey));
    expect(store.meta(trashElapsedKey), row['at']);
    expect(store.busyApart, isFalse);
  });

  test('review 137 D, E: the clock a year on, unlocked again and again '
      'within minutes, and across a start of the phone: kept; gone '
      'once 30 days passed', () async {
    final data = source();
    var ledger = await data.load();
    final id = await deleteOne(ledger);
    wall = wall.add(_day * 365);
    for (var i = 0; i < 3; i++) {
      up += _minute * 2;
      ledger = await data.load();
      ledger.checkDay();
    }
    expect(ledger.trash.all.single.entry.id, id);
    // The phone started again, the clock another year on: a day at most.
    (boot, up) = (2, _minute);
    wall = wall.add(_day * 365);
    ledger = await source().load();
    expect(ledger.trashDaysLeft(ledger.trash.all.single), 29);
    for (var d = 0; d < 28; d++) {
      pass(_day);
      ledger = await source().load();
    }
    expect(ledger.trash.all, hasLength(1));
    pass(_day);
    ledger.checkDay();
    expect(ledger.trash.all, isEmpty);
    await ledger.settled;
    expect((await source().load()).trash.all, isEmpty);
  });

  test('review 134 #4: read again (unlocked, or after a refused write), '
      'the book counts on with the count it had, never from what was kept '
      'before', () async {
    final data = source();
    final ledger = await data.load();
    await deleteOne(ledger);
    pass(_day * 10);
    ledger.checkDay();
    await ledger.settled;
    // As if what the count wrote since was lost.
    store.write((w) {
      w
        ..setMeta(trashElapsedKey, 0)
        ..setMeta(trashLookWallKey, wall.millisecondsSinceEpoch)
        ..setMeta(trashLookUpKey, up.inMilliseconds);
    }, counts: false);
    // Another run of the app reads what was kept: longer, never sooner.
    final cold = await source().load();
    expect(cold.trashDaysLeft(cold.trash.all.single), 30);
    // This one counts on.
    final again = await data.load();
    expect(again.trashDaysLeft(again.trash.all.single), 20);
  });

  test(
    'a book from a version before the count, and a backup restored '
    'over another count: their trash kept 30 days from the opening',
    () async {
      var ledger = await source().load();
      final id = await deleteOne(ledger);
      // The stamp of another book's count, a count this book does not keep
      // any more, and the keys a version before kept.
      final row = jsonDecode(store.row('trash', id)!.body) as Map;
      row['clock'] = 12345;
      row['at'] = 0;
      store.write((w) {
        w.put('trash', id, jsonEncode(row));
        for (final key in trashClockKeys) {
          w.setMeta(key, -1);
        }
        w.setMeta('trashSeen', 1);
      }, counts: false);
      pass(_day * 400);
      ledger = await source().load();
      expect(ledger.trashDaysLeft(ledger.trash.all.single), 30);
      pass(_day * 30);
      ledger = await source().load();
      expect(ledger.trash.all, isEmpty);
    },
  );

  test('review 139 LOW-4: an entry with no stamp written into a book '
      'counted past 30 days is kept 30 days from the opening', () async {
    var ledger = await source().load();
    final id = await deleteOne(ledger);
    pass(_day * 40);
    ledger = await source().load();
    expect(ledger.trash.all, isEmpty);
    // As a version that stamps none writes it (installed over this one,
    // then this one again).
    store.write((w) {
      w.put(
        'trash',
        id,
        jsonEncode({
          'on': '2026-11-29',
          'entry': {
            'id': id,
            'date': '2026-10-02',
            'type': 'expense',
            'amount': 50,
            'account': ledger.accounts.all.first.id,
            'category': '飲食日常',
          },
          '_v': 2,
        }),
      );
    }, counts: false);
    pass(_minute);
    ledger = await source().load();
    expect(ledger.trashDaysLeft(ledger.trash.all.single), 30);
    final row = jsonDecode(store.row('trash', id)!.body) as Map;
    expect(row['clock'], store.meta(trashClockKey));
    pass(_day * 29);
    ledger = await source().load();
    expect(ledger.trash.all, hasLength(1));
    pass(_day);
    ledger = await source().load();
    expect(ledger.trash.all, isEmpty);
  });

  test('review 139 LOW-2: the note of a deletion is kept 30 days by the '
      "count, the phone's clock a year on or not", () async {
    var ledger = await source().load();
    final id = await deleteOne(ledger);
    String? note() => store.row('gone', 'entry/$id')?.body;
    expect(
      jsonDecode(note()!),
      containsPair('clock', store.meta(trashClockKey)),
    );
    wall = wall.add(_day * 365);
    up += _minute * 2;
    ledger = await source().load();
    expect(note(), isNotNull);
    pass(_day * 30);
    ledger = await source().load();
    expect(note(), isNull);
  });
}
