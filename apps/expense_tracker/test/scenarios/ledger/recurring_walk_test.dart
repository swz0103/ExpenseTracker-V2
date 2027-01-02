// A random walk over one recurring item's life (confirm, 略過,
// pause + 恢復, delete a booking, move a booking a few days, a hand entry
// and its amount corrected later), checking that no booking settles
// nothing (a second booking of a day) and that bookDue never books a day
// twice. Fixed seeds, 300 walks of 60 steps; tagged `fuzz` as
// random_books_test.dart is, so a quick loop may leave it out.
@Tags(['fuzz'])
library;

import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a recurring item\'s random walk books no day twice', () {
    final failures = <String>[];
    for (var seed = 0; seed < 300; seed++) {
      final rnd = Random(seed);
      var now = DateTime.utc(2025, 1, 1 + rnd.nextInt(28));
      final day = 1 + rnd.nextInt(31);
      final weekly = rnd.nextInt(4) == 0;
      final item0 = Recurring(
        id: 'it',
        name: 'it',
        amount: 500,
        day: weekly ? 1 + rnd.nextInt(7) : day,
        unit: weekly ? RepeatUnit.week : RepeatUnit.month,
        account: 'bank',
        category: '居家',
        auto: rnd.nextBool(),
        start: DateTime.utc(2025, 1, 1),
      );
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 5000000)],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: [item0],
      );
      final log = <String>[];
      final dates = <String, DateTime>{};
      var n = 0;
      Recurring it() => ledger.recurring.all.single;
      List<Entry> bookings() => [
        for (final e in ledger.entries.all)
          if (e.recurring == 'it') e,
      ];
      for (var step = 0; step < 60; step++) {
        now = now.add(Duration(days: 1 + rnd.nextInt(weekly ? 5 : 12)));
        ledger.checkDay();
        final op = rnd.nextInt(10);
        try {
          switch (op) {
            case 0 || 1 || 2:
              if (it().auto) {
                ledger.recurringCommands.bookDue();
                log.add('$now bookDue');
              } else if (ledger.recurringCommands.confirm(it())) {
                log.add('$now confirm');
              }
            case 3:
              final p = ledger.recurringService.pendingDate(it());
              if (p != null && !p.isAfter(now)) {
                ledger.recurringCommands.skip(it(), p);
                log.add('$now skip $p');
              }
            case 4:
              ledger.recurringCommands.saveRecurring(
                it().copyWith(active: false),
              );
              log.add('$now pause');
            case 5:
              if (!it().active) {
                ledger.recurringCommands.resume(it());
                log.add('$now resume');
              }
            case 6:
              final b = bookings();
              if (b.isNotEmpty) {
                final e = b[rnd.nextInt(b.length)];
                ledger.entryCommands.remove(e.id);
                log.add('$now delete ${e.date}');
              }
            case 7:
              final b = bookings();
              if (b.isNotEmpty) {
                final e = b[rnd.nextInt(b.length)];
                // A few days off the day it was written on, however often:
                // one walked further than a week into the month before
                // stands for its day no more, and the day is asked for.
                final written = dates[e.id] ??= e.date;
                final moved = Entry(
                  id: e.id,
                  date: written.add(Duration(days: rnd.nextInt(7) - 3)),
                  type: e.type,
                  amount: e.amount,
                  account: e.account,
                  category: e.category,
                  recurring: e.recurring,
                );
                ledger.entryCommands.save([moved], replacing: [e.id]);
                log.add('$now move ${e.date} -> ${moved.date}');
              }
            case 8:
              final p = ledger.recurringService.pendingDate(it());
              if (p != null && !p.isAfter(now)) {
                ledger.entryCommands.add(
                  Entry(
                    id: 'hand${n++}',
                    date: p,
                    type: EntryType.expense,
                    amount: 500,
                    account: 'bank',
                    category: '居家',
                  ),
                );
                log.add('$now hand $p');
              }
            case 9:
              // A hand entry corrected later: its amount.
              final hand = [
                for (final e in ledger.entries.all)
                  if (e.id.startsWith('hand')) e,
              ];
              if (hand.isNotEmpty) {
                // The latest, so the walk's random steps stay the same.
                final e = hand.last;
                ledger.entryCommands.save(
                  [
                    Entry(
                      id: e.id,
                      date: e.date,
                      type: e.type,
                      amount: e.amount + 10,
                      account: e.account,
                      category: e.category,
                      recurring: e.recurring,
                    ),
                  ],
                  replacing: [e.id],
                );
                log.add('$now correct ${e.date}');
              }
            default:
              break;
          }
        } on RecordRefused catch (e) {
          log.add('$now refused ${e.issues}');
        }
        final settled = ledger.recurringService.settled(it());
        final orphans = [
          for (final e in bookings())
            if (!settled.containsKey(e.id)) e.date,
        ];
        if (orphans.isNotEmpty) {
          failures.add(
            'seed $seed weekly=$weekly day=${it().day} step $step: '
            'bookings settling nothing $orphans\n  ${log.join('\n  ')}',
          );
          break;
        }
      }
    }
    expect(failures.take(3), isEmpty, reason: '${failures.length} seeds');
  });

  test('a booking moved before the first month and back, then a '
      'walk of bookDue, books no month twice', () {
    final failures = <String>[];
    for (var seed = 0; seed < 100; seed++) {
      final rnd = Random(seed);
      final day = 1 + rnd.nextInt(28);
      // Paid early in the month, before the day it falls due.
      var now = DateTime.utc(2026, 3, 1 + rnd.nextInt(day));
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 5000000)],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: [
          Recurring(
            id: 'it',
            name: 'it',
            amount: 500,
            day: day,
            account: 'bank',
            category: '居家',
          ),
        ],
      );
      Entry paid(DateTime on) => Entry(
        id: 'first',
        date: on,
        type: EntryType.expense,
        amount: 500,
        account: 'bank',
        category: '居家',
        recurring: 'it',
      );
      final first = now;
      ledger.entryCommands.add(paid(first));
      final before = first.subtract(Duration(days: first.day + rnd.nextInt(3)));
      ledger.entryCommands.save([paid(before)], replacing: ['first']);
      ledger.entryCommands.save([paid(first)], replacing: ['first']);
      for (var step = 0; step < 12; step++) {
        now = now.add(Duration(days: 1 + rnd.nextInt(20)));
        ledger.checkDay();
        ledger.recurringCommands.bookDue();
      }
      final months = <String>{};
      final settled = ledger.recurringService.settled(
        ledger.recurring.all.single,
      );
      for (final d in settled.values) {
        final month = '${d.year}-${d.month}';
        if (d.isBefore(DateTime.utc(2026, 3)) || !months.add(month)) {
          failures.add('seed $seed day=$day first=$first: settles $d');
        }
      }
    }
    expect(failures.take(3), isEmpty, reason: '${failures.length} seeds');
  });

  test('moved before the first month, then a hand booking for the '
      'month written after its day: every booking settles its own month', () {
    final failures = <String>[];
    for (var seed = 0; seed < 100; seed++) {
      final rnd = Random(seed);
      final day = 12 + rnd.nextInt(17);
      var now = DateTime.utc(2026, 3, 1 + rnd.nextInt(day - 10));
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 5000000)],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: [
          Recurring(
            id: 'it',
            name: 'it',
            amount: 500,
            day: day,
            account: 'bank',
            category: '居家',
          ),
        ],
      );
      Entry paid(String id, DateTime on) => Entry(
        id: id,
        date: on,
        type: EntryType.expense,
        amount: 500,
        account: 'bank',
        category: '居家',
        recurring: 'it',
      );
      ledger.entryCommands.add(paid('first', now));
      // February's payment, dated in February.
      final feb = DateTime.utc(2026, 2, 20 + rnd.nextInt(9));
      ledger.entryCommands.save([paid('first', feb)], replacing: ['first']);
      // March's, written by hand some days after its day, dated before it.
      now = DateTime.utc(2026, 3, day + 1 + rnd.nextInt(3));
      ledger.checkDay();
      final march = DateTime.utc(2026, 3, day - 1 - rnd.nextInt(5));
      ledger.entryCommands.add(paid('march', march));
      final settled = ledger.recurringService.settled(
        ledger.recurring.all.single,
      );
      final feb2 = settled['first'];
      final mar2 = settled['march'];
      if (feb2 == null ||
          feb2.month != 2 ||
          mar2 == null ||
          mar2.month != 3 ||
          ledger.recurringCommands.bookDue().booked != 0) {
        failures.add(
          'seed $seed day=$day feb=$feb march=$march at $now: $settled',
        );
      }
    }
    expect(failures.take(3), isEmpty, reason: '${failures.length} seeds');
  });

  test('a payment of the month before the first, in its last week, '
      'whose first day is already paid, opens its own month', () {
    final failures = <String>[];
    for (var seed = 0; seed < 60; seed++) {
      final rnd = Random(seed);
      final day = 1 + rnd.nextInt(5);
      var now = DateTime.utc(2027, 1, day);
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 5000000)],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: [
          Recurring(
            id: 'it',
            name: 'it',
            amount: 500,
            day: day,
            account: 'bank',
            category: '居家',
          ),
        ],
      );
      Entry paid(String id, DateTime on) => Entry(
        id: id,
        date: on,
        type: EntryType.expense,
        amount: 500,
        account: 'bank',
        category: '居家',
        recurring: 'it',
      );
      // January's, on its day; then December's, paid late in its last
      // week and written afterwards, some days into February or later.
      ledger.entryCommands.add(paid('jan', DateTime.utc(2027, 1, day)));
      now = DateTime.utc(2027, 2, day + 1 + rnd.nextInt(20));
      ledger.checkDay();
      // Within slipDays of January's day, so it looks paid early.
      final dec = DateTime.utc(
        2026,
        12,
        31 - rnd.nextInt(RecurringService.slipDays + 1 - day),
      );
      ledger.entryCommands.add(paid('dec', dec));
      final item = ledger.recurring.all.single;
      final settled = ledger.recurringService.settled(item);
      final pending = ledger.recurringService.due;
      if (item.movedBack != DateTime.utc(2026, 12) ||
          settled['jan'] != DateTime.utc(2027, 1, day) ||
          settled['dec'] != DateTime.utc(2026, 12, day) ||
          pending.length != 1) {
        failures.add(
          'seed $seed day=$day dec=$dec at $now: back=${item.movedBack} '
          '$settled due=${pending.length}',
        );
      }
    }
    expect(failures.take(3), isEmpty, reason: '${failures.length} seeds');
  });

  test('a never-booked item, saved now or kept from before, keeps '
      'every day it was asked for across the turns of the month', () {
    final failures = <String>[];
    for (var seed = 0; seed < 200; seed++) {
      final rnd = Random(seed);
      var now = DateTime.utc(2025, 1 + rnd.nextInt(12), 1 + rnd.nextInt(28));
      final weekly = rnd.nextInt(4) == 0;
      // A start set back, the day it is made, or ahead.
      final start = now.add(Duration(days: rnd.nextInt(120) - 60));
      final item = Recurring(
        id: 'it',
        name: 'it',
        amount: 500,
        day: weekly ? 1 + rnd.nextInt(7) : start.day,
        unit: weekly ? RepeatUnit.week : RepeatUnit.month,
        account: 'bank',
        category: '居家',
        start: start,
      );
      // Kept from before (given its first month by book step 8), or saved
      // today.
      final kept = rnd.nextBool();
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: kept ? [item.copyWith(firstDue: item.startMonth)] : const [],
      );
      if (!kept) ledger.recurringCommands.saveRecurring(item);
      Set<DateTime> asked() => ledger.recurringService
          .unpostedDates(
            ledger.recurring.all.single,
            from: DateTime.utc(2024, 1, 1),
            to: now,
          )
          .toSet();
      var before = asked();
      for (var step = 0; step < 30; step++) {
        now = now.add(Duration(days: 1 + rnd.nextInt(20)));
        ledger.checkDay();
        final after = asked();
        final lost = before.difference(after);
        if (lost.isNotEmpty) {
          failures.add(
            'seed $seed (${kept ? 'kept' : 'saved'}) on $now: '
            'no longer asked for $lost',
          );
          break;
        }
        before = after;
      }
    }
    expect(failures, isEmpty, reason: failures.take(5).join('\n'));
  });
}
