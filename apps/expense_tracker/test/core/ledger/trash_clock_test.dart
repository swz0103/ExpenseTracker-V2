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
        'what is deleted then is kept as deleted on the day believed', () {
      final kept = <(DateTime?, String, DateTime?, DateTime?)>[];
      final clock = TrashClock(
        seen: oct20,
        saw: [oct20],
        keep: (seen, saw, liftFrom, liftTo) =>
            kept.add((seen, '$saw', liftFrom, liftTo)),
      );
      expect(clock.from(oct20), oct20.subtract(trashRetention));
      expect(kept, isEmpty, reason: 'nothing changed');
      expect(clock.from(later(1)), later(1).subtract(trashRetention));
      expect(clock.from(later(4)), later(4).subtract(trashRetention));
      // The same day again: nothing to keep.
      expect(clock.from(later(4)), later(4).subtract(trashRetention));
      // Review 122 #2: a day back is never believed.
      expect(clock.from(later(2)), later(4).subtract(trashRetention));
      expect(clock.seen, later(4));
      expect(clock.deletedOn(later(2)), later(4));
      expect(clock.lift, isNull, reason: 'no jump since');
      expect(kept, [
        (later(1), '${[oct20, later(1)]}', null, null),
        (later(4), '${[oct20, later(1), later(4)]}', null, null),
        (later(4), '${[oct20, later(1), later(4), later(2)]}', later(4), null),
      ]);
      // The next day believed: those deleted while the clock was behind
      // stay kept as deleted on the day believed then.
      expect(clock.from(later(5)), later(5).subtract(trashRetention));
      expect(clock.lift, isNull);
      expect(clock.liftFrom, later(4));
    });

    test('before any day is believed nothing is let go; then the '
        'earliest of three different days is', () {
      final clock = TrashClock();
      expect(clock.from(oct20), TrashClock.beforeAll);
      expect(clock.from(later(1)), TrashClock.beforeAll);
      expect(clock.seen, isNull);
      expect(clock.deletedOn(later(1)), later(1));
      expect(clock.from(later(2)), oct20.subtract(trashRetention));
      expect(clock.seen, oct20);
      expect(clock.lift, isNull, reason: 'no day believed before');
    });

    test('a year on is believed on the third different day the clock says '
        'up to it, not before', () {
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
      // The third different day so far on: believed, the clock as like
      // right as not; what was deleted on a day after the one believed
      // before waits to be kept as deleted on it.
      expect(clock.from(on(2)), later(1));
      expect(clock.seen, ahead);
      final lift = clock.lift!;
      expect(lift, (from: later(1), to: ahead));
      clock.lifted(lift);
      expect(clock.lift, isNull);
      // Looked again the same day: a step on from the day believed.
      expect(clock.from(on(2)), on(2).subtract(trashRetention));
    });

    test('review 130 #1: a clock flipping each day between a year on and '
        'the right day is never believed a year on', () {
      final clock = TrashClock(seen: oct20, saw: [oct20]);
      final ahead = DateTime.utc(2027, 10, 20);
      for (var day = 1; day <= 10; day++) {
        clock
          ..from(ahead)
          ..from(ahead.add(Duration(days: day)));
        expect(clock.from(later(day)), later(day).subtract(trashRetention));
      }
      expect(clock.seen, later(10));
      expect(clock.lift, isNull);
    });

    test('a lift is noted done only once kept, and only the one made', () {
      final clock = TrashClock(seen: oct20, saw: [oct20]);
      final ahead = DateTime.utc(2027, 10, 20);
      for (var day = 0; day < 3; day++) {
        clock.from(ahead.add(Duration(days: day)));
      }
      final lift = clock.lift!;
      clock.lifted((from: lift.from, to: later(2)));
      expect(clock.lift, lift, reason: 'not the one pending');
      clock.lifted(lift);
      expect(clock.lift, isNull);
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
      final clock = TrashClock(seen: oct20, saw: [oct20]);
      for (var week = 1; week <= 6; week++) {
        clock.from(later(7 * week));
        if (clock.lift case final lift?) clock.lifted(lift);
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

    test('review 130 #5: behind on three different days, the day believed '
        'moves back to the latest of them, letting go of nothing sooner', () {
      final clock = TrashClock(seen: later(40), saw: [later(40)]);
      final held = later(40).subtract(trashRetention);
      expect(clock.from(later(1)), held);
      expect(clock.from(later(2)), held);
      expect(clock.seen, later(40));
      expect(clock.from(later(3)), later(3).subtract(trashRetention));
      expect(clock.seen, later(3));
      expect(clock.deletedOn(later(3)), later(3));
      expect(clock.liftFrom, later(3));
    });

    test('review 130 #1, #5: in one run, a day is looked at only a step on '
        'for each hour the app has run', () {
      var running = Duration.zero;
      final clock = TrashClock(
        seen: oct20,
        saw: [oct20],
        running: () => running,
      );
      final held = oct20.subtract(trashRetention);
      expect(clock.from(oct20), held, reason: 'the first look is looked at');
      running = const Duration(minutes: 1);
      expect(clock.from(later(3)), held);
      expect(clock.saw, [oct20], reason: 'not looked at');
      running = const Duration(hours: 1);
      expect(clock.from(later(3)), later(3).subtract(trashRetention));
      running = const Duration(hours: 1, minutes: 1);
      final ahead = DateTime.utc(2027, 10, 20);
      expect(clock.from(ahead), later(3).subtract(trashRetention));
      expect(clock.saw, [oct20, later(3)]);
      // Started again: the first look of a run is looked at.
      final again = TrashClock(seen: clock.seen, saw: clock.saw)..from(ahead);
      expect(again.saw, [oct20, later(3), ahead]);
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

  test('review 130 #2: an entry deleted while the clock said a year on '
      'keeps that day, never moved back however the clock goes', () {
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
    for (var day = 1; day <= 60; day++) {
      now = later(day);
      ledger.checkDay();
    }
    expect(ledger.trash.all.single.on, DateTime.utc(2027, 10, 20));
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
      trashClock: TrashClock(seen: oct20, saw: [oct20])..from(ahead),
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
      int days(DateTime day) => day.difference(DateTime.utc(1970)).inDays;
      // A book just made believes the day it is made.
      expect(store!.meta(trashSeenKey), days(oct20));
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
