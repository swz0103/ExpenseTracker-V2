// Review 66: a random walk over one recurring item's life (confirm, 略過,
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
  test('review 66: a recurring item\'s random walk books no day twice', () {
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
                final moved = Entry(
                  id: e.id,
                  date: e.date.add(Duration(days: rnd.nextInt(7) - 3)),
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
              // A hand entry corrected later (review 66 3): its amount.
              final hand = [
                for (final e in ledger.entries.all)
                  if (e.id.startsWith('hand')) e,
              ];
              if (hand.isNotEmpty) {
                // The latest, so the walk's random steps stay as review 66 ran them.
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
}
