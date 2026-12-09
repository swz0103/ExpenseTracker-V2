// Review 111, R111-1: a recurring item's bookings are read from an index
// the entries keep up to date (`EntryReader.ofRecurring`), not grouped
// from the whole book after every save, and a booking put back checks
// the item's bookings alone for one booking its day since. Fixed seeds;
// tagged `fuzz` as the other random walks are.
@Tags(['fuzz'])
library;

import 'dart:math';

import 'package:core/time/utc_days.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

/// Over random runs on three items (monthly on the 5th, monthly on the
/// 31st, weekly), with bookings added, edited (amount, another item or
/// none), moved a few days, deleted alone or several together, put back
/// one by one or undone together, entries written by hand on a due day
/// (linked to the automatic item as its days are booked), days let go,
/// and the day turned forward:
/// - each item's bookings are those of a walk of the whole book, oldest
///   day first and within a day in the order written;
/// - what is settled, pending, next, due and still to come, and the day
///   each booking settles, are what a ledger made afresh from the same
///   entries (every index worked out from the whole book) answers;
/// - a booking put back comes back unlinked exactly when a walk of the
///   whole book finds another booking of its day.
void main() {
  const accounts = [Account('bank', '銀行', AccountKind.bank, 5000000)];
  final categories = [Category('居家', 'home', 0xFF5B8DB0)];
  final start = DateTime.utc(2025, 1, 1);
  final items = [
    Recurring(
      id: 'm5',
      name: '房租',
      amount: 500,
      day: 5,
      account: 'bank',
      category: '居家',
      auto: true,
      start: start,
    ),
    Recurring(
      id: 'm31',
      name: '月底',
      amount: 700,
      day: 31,
      account: 'bank',
      category: '居家',
      start: start,
    ),
    Recurring(
      id: 'w3',
      name: '每週',
      amount: 90,
      day: 3,
      unit: RepeatUnit.week,
      account: 'bank',
      category: '居家',
      start: start,
    ),
  ];

  for (var seed = 1; seed <= 6; seed++) {
    test('seed $seed', () {
      final r = Random(seed);
      var now = DateTime.utc(2025, 3, 10);
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: accounts,
        categories: categories,
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: items,
      );
      var n = 0;
      List<String> ids(Iterable<Entry> es) => [for (final e in es) e.id];
      Recurring pick() =>
          ledger.recurring.all[r.nextInt(ledger.recurring.all.length)];
      Entry? anyBooking() {
        final b = [
          for (final e in ledger.entries.all)
            if (e.recurring != null) e,
        ];
        return b.isEmpty ? null : b[r.nextInt(b.length)];
      }

      Entry like(Entry e, {DateTime? date, int? amount, String? recurring}) =>
          Entry(
            id: e.id,
            date: date ?? e.date,
            type: e.type,
            amount: amount ?? e.amount,
            account: e.account,
            category: e.category,
            recurring: recurring,
          );

      final gone = <Entry>[];
      final together = <List<Entry>>[];
      var putBack = 0;
      var unlinkedBack = 0;
      var tried = 0;

      void compare(String step) {
        final fresh = Ledger(
          today: now,
          accounts: accounts,
          categories: categories,
          entries: [...ledger.entries.all],
          entryPlaces: [
            for (final e in ledger.entries.all) ledger.entries.orderOf(e.id),
          ],
          holdings: const [],
          budgets: const [],
          recurring: [...ledger.recurring.all],
          trash: [...ledger.trash.all],
        );
        final got = ledger.recurringService;
        final want = fresh.recurringService;
        for (final item in ledger.recurring.all) {
          final whole = [
            for (final e in ledger.entries.all)
              if (e.recurring == item.id) e,
          ];
          whole.sort((a, b) {
            final byDay = a.date.compareTo(b.date);
            return byDay != 0
                ? byDay
                : ledger.entries
                      .orderOf(a.id)
                      .compareTo(ledger.entries.orderOf(b.id));
          });
          final why = '$step ${item.id}';
          expect(ids(got.bookingsOf(item)), ids(whole), reason: why);
          expect(got.settled(item), want.settled(item), reason: why);
          expect(got.pendingDate(item), want.pendingDate(item), reason: why);
          expect(got.nextDate(item), want.nextDate(item), reason: why);
          expect(
            got.firstOpenMonth(item),
            want.firstOpenMonth(item),
            reason: why,
          );
          expect(
            got.unpostedDates(item, from: start, to: now),
            want.unpostedDates(item, from: start, to: now),
            reason: why,
          );
          expect(
            {
              for (final MapEntry(:key, :value) in got.bookedDays(item).entries)
                key: value.id,
            },
            {
              for (final MapEntry(:key, :value)
                  in want.bookedDays(item).entries)
                key: value.id,
            },
            reason: why,
          );
        }
        expect(
          [for (final i in got.due) i.id],
          [for (final i in want.due) i.id],
          reason: step,
        );
        expect(
          [for (final i in got.upcoming) i.id],
          [for (final i in want.upcoming) i.id],
          reason: step,
        );
        for (final e in ledger.entries.all) {
          expect(got.dueDayOf(e), want.dueDayOf(e), reason: '$step ${e.id}');
        }
      }

      /// Whether a walk of the whole book finds a booking other than [e]
      /// of the day [e] stood for when it was deleted.
      bool bookedElsewhere(Entry e) {
        final kept = ledger.trash.all.where((t) => t.entry.id == e.id);
        final day = kept.firstOrNull?.letGo ?? dayOf(e.date);
        return ledger.entries.all.any(
          (o) =>
              o.id != e.id &&
              o.recurring == e.recurring &&
              ledger.recurringService.dueDayOf(o) == day,
        );
      }

      for (var step = 0; step < 250; step++) {
        final label = 'seed $seed step $step';
        final op = r.nextInt(17);
        switch (op) {
          case 0 || 1:
            final item = pick();
            ledger.entryCommands.add(
              Entry(
                id: 'b${n++}',
                date: now.subtract(Duration(days: r.nextInt(70) - 5)),
                type: EntryType.expense,
                amount: item.amount,
                account: 'bank',
                category: '居家',
                recurring: item.id,
              ),
            );
          case 2:
            // Its pending day written by hand, or booked: often the day
            // of a booking just deleted.
            final item = pick();
            final booked = r.nextBool();
            if (ledger.recurringService.pendingDate(item) case final p?
                when !p.isAfter(now)) {
              ledger.entryCommands.add(
                Entry(
                  id: 'h${n++}',
                  recurring: booked ? item.id : null,
                  date: p,
                  type: EntryType.expense,
                  amount: item.amount,
                  account: 'bank',
                  category: '居家',
                ),
              );
            }
          case 3:
            // Moved a few days, or its amount corrected.
            if (anyBooking() case final e?) {
              final moved = r.nextBool()
                  ? like(
                      e,
                      date: e.date.add(Duration(days: r.nextInt(7) - 3)),
                      recurring: e.recurring,
                    )
                  : like(e, amount: e.amount + 1, recurring: e.recurring);
              ledger.entryCommands.save([moved], replacing: [e.id]);
            }
          case 4:
            // Linked to another item, or to none.
            if (anyBooking() case final e?) {
              final to = r.nextInt(3) == 0 ? null : pick().id;
              ledger.entryCommands.save(
                [like(e, recurring: to)],
                replacing: [e.id],
              );
            }
          case 5:
            if (anyBooking() case final e?) {
              if (ledger.entryCommands.remove(e.id) case final x?) gone.add(x);
            }
          case 13 || 14:
            // The automatic item's days booked, a day written by hand
            // linked to it.
            ledger.recurringCommands.bookDue();
          case 12:
            // A day written by hand and linked to the automatic item,
            // deleted, and the day booked again: put back later, it comes
            // back unlinked (review 73 #3a). The day turned to it when
            // still to come.
            final auto = ledger.recurring.byId('m5')!;
            if (ledger.recurringService.pendingDate(auto) case final p?) {
              if (p.isAfter(now)) {
                now = p;
                ledger.checkDay();
              }
              final id = 'h${n++}';
              ledger.entryCommands.add(
                Entry(
                  id: id,
                  date: p,
                  type: EntryType.expense,
                  amount: auto.amount,
                  account: 'bank',
                  category: '居家',
                ),
              );
              ledger.recurringCommands.bookDue();
              if (ledger.entryCommands.remove(id) case final x?) gone.add(x);
              ledger.recurringCommands.bookDue();
            }
          case 6 || 15 || 16 when gone.isNotEmpty:
            final e = gone.removeAt(
              r.nextBool() ? gone.length - 1 : r.nextInt(gone.length),
            );
            if (ledger.entries.byId(e.id) != null) break;
            if (!ledger.trash.all.any((t) => t.entry.id == e.id)) break;
            final unlinked = e.recurring != null && bookedElsewhere(e);
            tried++;
            if (ledger.entryCommands.restore(e)) {
              putBack++;
              if (unlinked) unlinkedBack++;
              final back = ledger.entries.byId(e.id)!;
              expect(
                back.recurring,
                unlinked ? null : e.recurring,
                reason: '$label put back',
              );
            }
          case 7:
            final some = [
              for (final e in ledger.entries.all)
                if (r.nextInt(4) == 0) e.id,
            ].take(4).toList();
            final removed = ledger.entryCommands.removeAll(some);
            if (removed.isNotEmpty) together.add(removed);
          case 8 when together.isNotEmpty:
            ledger.entryCommands.restoreAll(together.removeLast());
          case 9:
            final item = pick();
            if (ledger.recurringService.pendingDate(item) case final p?
                when !p.isAfter(now)) {
              ledger.recurringCommands.skip(item, p);
            }
          default:
            now = now.add(Duration(days: r.nextInt(12)));
            ledger.checkDay();
        }
        compare(label);
      }
      printOnFailure('$tried tried, $putBack put back, $unlinkedBack unlinked');
      expect(putBack, greaterThan(0), reason: 'seed $seed put none back');
      expect(unlinkedBack, greaterThan(0), reason: 'seed $seed unlinked none');
    });
  }
}
