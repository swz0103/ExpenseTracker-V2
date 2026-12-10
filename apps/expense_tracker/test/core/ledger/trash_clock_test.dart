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
  TrashLook look(Duration wall, {int boot = 1, Duration? up}) =>
      (wall: oct20.add(wall), boot: boot, up: up ?? wall);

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

    test('across a start of the phone, an uptime gone back or none told: '
        'at most a day', () {
      final last = look(Duration.zero, up: _day * 50);
      for (final now in [
        look(_day * 365, boot: 2, up: _day * 80),
        look(_day * 365, up: _day),
      ]) {
        expect(TrashClock.credit(last, now), TrashClock.startAllowance);
      }
      expect(
        TrashClock.credit(last, look(_minute * 30, boot: 2, up: _day)),
        _minute * 30,
      );
    });

    test('no look before: nothing', () {
      expect(TrashClock.credit(null, look(_day * 365)), Duration.zero);
    });
  });

  group('stamps', () {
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

    test('one of another count, or none, counts from when this one began', () {
      var now = look(Duration.zero);
      final clock = TrashClock(id: 7, look: () => now)..observe();
      now = look(_day * 10);
      clock.observe();
      expect(clock.ageOf(null), _day * 10);
      expect(clock.ageOf((clock: 8, at: _day * 400)), _day * 10);
      // One ahead of the count (kept, the count not): none yet.
      expect(clock.ageOf((clock: 7, at: _day * 11)), Duration.zero);
    });

    test('a count is named at random, never 0', () {
      final ids = {for (var i = 0; i < 50; i++) TrashClock.newId()};
      expect(ids.length, greaterThan(45));
      expect(ids.every((id) => id > 0 && id < 1 << 31), isTrue);
    });
  });

  group('kept as meta', () {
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
    TrashUptime.phone = () => (wall: wall, boot: boot, up: up);
    addTearDown(() => TrashUptime.phone = null);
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
      expect(
        store.meta(trashElapsedKey),
        greaterThanOrEqualTo(row['at'] as int),
      );
      expect(ledger.trashDaysLeft(ledger.trash.all.single), 30);
    },
  );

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
}
