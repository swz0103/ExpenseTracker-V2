@Tags(['timing'])
library;

import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/held.dart';
import '../support/timing_gate.dart';

/// A card's balance read cold on a book heavy in instalments (review 106
/// #2): billedPeriods walked every statement of a plan on each read,
/// three and a half times slower than before (855 ms to 2,962 ms at
/// 100,000 entries); it counts on the steps kept with the entry now.
///
/// On a book of 100,000 entries from 2021 on, half on a card closing on
/// the 31st and 20,000 of those in 24 or 36 instalments, `balance('card')`
/// on a ledger just made is gated as a share of the same book with every
/// purchase paid at once, the least of [gateTries] runs each. With
/// `BENCH=1` the times are printed.
void main() {
  final bench = Platform.environment['BENCH'] != null;
  final today = DateTime.utc(2026, 10, 4);
  final first = DateTime.utc(2021, 1, 1);
  final days = today.difference(first).inDays;

  List<Entry> book({required bool instalments}) => [
    for (var i = 0; i < 100000; i++)
      Entry(
        id: 'e$i',
        date: first.add(Duration(days: i * days ~/ 100000)),
        type: EntryType.expense,
        amount: 1000 + i % 9000,
        account: i.isEven ? 'card' : 'bank',
        category: '購物休閒',
        installments: instalments && i.isEven && (i ~/ 2) % 5 < 2
            ? (i % 20 == 0 ? 24 : 36)
            : 1,
      ),
  ];

  Ledger ledgerOf(List<Entry> entries) => Ledger(
    today: today,
    // New accounts and entries each time: what is kept with them (a
    // card's schedule, an entry's billing steps) starts cold.
    accounts: [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('card', '卡', AccountKind.card, 0, closingDay: 31, dueDay: 15),
    ],
    categories: const [],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  test(
    'a card\'s balance read cold is not slowed by its instalments',
    () async {
      expect(
        book(instalments: true).where((e) => e.installments > 1),
        hasLength(20000),
      );

      Future<int> cold({required bool instalments}) =>
          leastOf(gateTries, () async {
            final ledger = ledgerOf(book(instalments: instalments));
            final watch = Stopwatch()..start();
            ledger.balanceService.balance('card');
            return watch.elapsedMicroseconds;
          });
      await timingGate('instalment_balance', () async {
        final withPlans = await cold(instalments: true);
        final without = await cold(instalments: false);
        if (bench) {
          // ignore: avoid_print
          print('with instalments $withPlans µs; without $without µs');
        }
        return Bounded({
          'with instalments ($withPlans µs) of without ($without µs)':
              Bound.atMost(withPlans / without, _most),
        });
      });
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// The largest share of the book without instalments the book with them
/// may take: about twice the largest measured (thresholds.md).
const _most = 30.0;
