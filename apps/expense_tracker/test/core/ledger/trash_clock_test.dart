import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:core/constants/retention.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/trash_clock_kept.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

/// COR-03, WP4-B3: a clock set wrong for a moment never empties the trash.
void main() {
  final oct20 = DateTime.utc(2026, 10, 20);
  DateTime later(int days) => oct20.add(Duration(days: days));

  group('TrashClock', () {
    test('a day or a few on is believed at once; a day back is not, and '
        'what is deleted then waits for the next day believed', () {
      final kept = <(DateTime, String, DateTime?)>[];
      final clock = TrashClock(
        keep: (seen, saw, liftFrom) => kept.add((seen, '$saw', liftFrom)),
      );
      expect(clock.from(oct20), oct20.subtract(trashRetention));
      expect(clock.from(later(1)), later(1).subtract(trashRetention));
      expect(clock.from(later(4)), later(4).subtract(trashRetention));
      // The same day again: nothing to keep.
      expect(clock.from(later(4)), later(4).subtract(trashRetention));
      // Review 122 #2: a day back is never believed.
      expect(clock.from(later(2)), later(4).subtract(trashRetention));
      expect(clock.seen, later(4));
      expect(clock.deletedOn(later(2)), later(4));
      expect(clock.lift, isNull, reason: 'no day believed since');
      expect(kept, [
        (oct20, '${[oct20]}', null),
        (later(1), '${[oct20, later(1)]}', null),
        (later(4), '${[oct20, later(1), later(4)]}', null),
        (later(4), '${[oct20, later(1), later(4), later(2)]}', later(4)),
      ]);
      // The next day believed: those deleted on the day believed while
      // the clock was behind are kept as deleted on it.
      expect(clock.from(later(5)), later(5).subtract(trashRetention));
      expect(clock.lift, (from: later(4), to: later(5)));
      clock.lifted();
      expect(clock.lift, isNull);
      expect(clock.liftFrom, isNull);
      expect(kept.last, (later(5), '${clock.saw}', null));
    });

    test('a year on is believed on the third of the last five days the '
        'trash looked that comes up to it, not before', () {
      final clock = TrashClock(seen: oct20, saw: [oct20]);
      final ahead = DateTime.utc(2027, 10, 20);
      DateTime on(int days) => ahead.add(Duration(days: days));
      final held = oct20.subtract(trashRetention);
      expect(clock.from(ahead), held);
      expect(clock.from(ahead), held, reason: 'opened again the same day');
      // Review 119: the day turning once under the wrong clock is not
      // enough.
      expect(clock.from(on(1)), held);
      expect(clock.seen, oct20);
      expect(clock.latest, on(1));
      // The third day so far on: believed, the clock as like right as not;
      // what was deleted on a day between, by a clock not believed, waits
      // to be kept as deleted on it.
      expect(clock.from(on(2)), later(1));
      expect(clock.seen, ahead);
      expect(clock.lift, (from: later(1), to: ahead));
      clock.lifted();
      // Looked again the same day: a step on from the day believed.
      expect(clock.from(on(2)), on(2).subtract(trashRetention));
    });

    test('a year on, put right before a third day: never believed', () {
      final clock = TrashClock(seen: oct20, saw: [oct20]);
      final ahead = DateTime.utc(2027, 10, 20);
      final held = oct20.subtract(trashRetention);
      expect(clock.from(ahead), held);
      expect(clock.from(ahead.add(const Duration(days: 1))), held);
      // Put right the next day: believed, a day on.
      expect(clock.from(later(1)), later(1).subtract(trashRetention));
      for (var day = 2; day <= 5; day++) {
        expect(clock.from(later(day)), later(day).subtract(trashRetention));
      }
      expect(clock.seen, later(5));
      expect(clock.saw, [later(1), later(2), later(3), later(4), later(5)]);
      expect(clock.lift, isNull);
    });

    test('review 122 #3: opened once a week, the trash goes by the day '
        'two weeks back', () {
      final clock = TrashClock();
      for (var week = 0; week <= 5; week++) {
        clock
          ..from(later(7 * week))
          ..lifted();
      }
      expect(clock.from(later(42)), later(28).subtract(trashRetention));
      expect(clock.seen, later(28));
    });

    test('a clock behind keeps what is deleted on the day believed', () {
      final clock = TrashClock(seen: oct20, saw: [oct20]);
      final back = oct20.subtract(const Duration(days: 60));
      expect(clock.from(back), oct20.subtract(trashRetention));
      expect(clock.deletedOn(back), oct20);
      expect(clock.deletedOn(later(1)), later(1));
      expect(clock.liftFrom, oct20);
    });
  });

  Entry spend(String id) => Entry(
    id: id,
    date: DateTime.utc(2026, 10, 1),
    type: EntryType.expense,
    amount: 100,
    account: 'bank',
  );

  test('the day turning to a year on with the app open, then put right, '
      'leaves the trash as it was', () {
    var now = oct20;
    final ledger = Ledger(
      today: now,
      clock: () => now,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [Trashed(spend('lunch'), DateTime.utc(2026, 10, 19))],
    );
    now = DateTime.utc(2027, 10, 20);
    ledger.checkDay();
    expect(ledger.trash.all, hasLength(1));
    now = later(1);
    ledger.checkDay();
    expect(ledger.trash.all, hasLength(1));
    // And it still goes in its time, 30 days after it was deleted.
    for (var day = 2; day <= 29; day++) {
      now = later(day);
      ledger.checkDay();
    }
    expect(ledger.trash.all, hasLength(1), reason: '30 days kept');
    now = later(30);
    ledger.checkDay();
    expect(ledger.trash.all, isEmpty);
  });

  test('review 119: the day turning twice to a year on with the app open '
      'still leaves the trash as it was', () {
    var now = oct20;
    final ledger = Ledger(
      today: now,
      clock: () => now,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [Trashed(spend('lunch'), DateTime.utc(2026, 10, 19))],
    );
    now = DateTime.utc(2027, 10, 20);
    ledger.checkDay();
    now = DateTime.utc(2027, 10, 21);
    ledger.checkDay();
    expect(ledger.trash.all, hasLength(1));
  });

  test('an entry deleted while the clock ran a year ahead, once the clock '
      'is put right, counts as deleted that day: let go 30 days after it, '
      'not a year on (review 119)', () {
    var now = oct20;
    final ledger = Ledger(
      today: now,
      clock: () => now,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [Trashed(spend('ahead'), DateTime.utc(2027, 10, 20))],
    );
    expect(ledger.trash.all.single.on, oct20);
    for (var day = 1; day <= 30; day++) {
      now = later(day);
      ledger.checkDay();
    }
    expect(ledger.trash.all, hasLength(1));
    now = later(31);
    ledger.checkDay();
    expect(ledger.trash.all, isEmpty);
  });

  test('one deleted on a day far on not yet believed keeps its day: '
      'believed after, it goes 30 days after that day', () {
    final ahead = DateTime.utc(2027, 10, 20);
    var now = ahead;
    final ledger = Ledger(
      today: now,
      clock: () => now,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [Trashed(spend('far'), ahead)],
      trashClock: TrashClock(seen: oct20)..from(ahead),
    );
    expect(ledger.trash.all.single.on, ahead);
    for (var day = 1; day <= 30; day++) {
      now = ahead.add(Duration(days: day));
      ledger.checkDay();
    }
    expect(ledger.trash.all.single.on, ahead);
    now = ahead.add(const Duration(days: 31));
    ledger.checkDay();
    expect(ledger.trash.all, isEmpty);
  });

  group('kept with the book', () {
    late Directory directory;
    late File file;
    final key = StorageKey.random();
    var now = oct20;
    EncryptedDatabase? store;

    Future<Ledger> reopen([Ledger? ledger]) async {
      if (ledger != null) await ledger.settled;
      store?.close();
      final opened = EncryptedDatabase.open(file, key);
      store = opened;
      return SqlLedgerDataSource(
        opened,
        clock: FixedClock(UtcInstant(now.add(const Duration(hours: 4)))),
      ).load();
    }

    setUp(() {
      directory = Directory.systemTemp.createTempSync('trash-clock-');
      file = File('${directory.path}/ledger.db');
      now = oct20;
    });

    tearDown(() {
      store?.close();
      store = null;
      directory.deleteSync(recursive: true);
    });

    test('opened once with the clock a year on, then put right: the '
        'trash is kept, and goes 30 days after the deletion', () async {
      var ledger = await reopen();
      final cash = ledger.accounts.all.first;
      final entry = Entry(
        id: ledger.newId(),
        date: DateTime.utc(2026, 10, 2),
        type: EntryType.expense,
        amount: 50,
        account: cash.id,
        category: '飲食日常',
      );
      ledger.entryCommands.add(entry);
      ledger.entryCommands.remove(entry.id);
      ledger = await reopen(ledger);
      expect(ledger.trash.all, hasLength(1));
      // Set a year on: opened twice that day, and the next.
      now = DateTime.utc(2027, 10, 20);
      ledger = await reopen(ledger);
      expect(ledger.trash.all, hasLength(1));
      ledger = await reopen(ledger);
      expect(ledger.trash.all, hasLength(1));
      now = DateTime.utc(2027, 10, 21);
      ledger = await reopen(ledger);
      expect(ledger.trash.all, hasLength(1));
      int days(DateTime day) => day.difference(DateTime.utc(1970)).inDays;
      expect(store!.meta(trashSeenKey), days(oct20));
      expect(store!.meta(trashSawKey), 3);
      expect(store!.meta(trashSawDayKey(2)), days(DateTime.utc(2027, 10, 21)));
      // Put right the next day.
      now = later(1);
      ledger = await reopen(ledger);
      expect(ledger.trash.all, hasLength(1));
      expect(store!.meta(trashSeenKey), days(later(1)));
      expect(store!.meta(trashLiftKey), -1);
      // Day by day to 30 days after: still there; the day after, gone.
      for (var day = 2; day <= 30; day++) {
        now = later(day);
        ledger = await reopen(ledger);
      }
      expect(ledger.trash.all, hasLength(1));
      now = later(31);
      ledger = await reopen(ledger);
      expect(ledger.trash.all, isEmpty);
    });
  });
}
