import 'dart:math';

import 'package:expense_tracker/src/app/ledger_cards.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/testing.dart';

import '../../baseline/baseline_ledger.dart';

/// 未出帳 is what the next statement will ask: once a statement is paid
/// its card leads with it, so it has to be the very sum 應繳 says on the
/// day after the close.

const _card = Account('card', '卡', AccountKind.card, 0, closingDay: 7);

Ledger _at(DateTime today, List<Entry> entries, {Account card = _card}) =>
    ledgerOf(
      today: today,
      accounts: [const Account('bank', '銀行', AccountKind.bank, 900000), card],
      entries: entries,
    );

Entry _spend(String id, DateTime on, int amount, {int installments = 0}) =>
    entryOf(
      id,
      on,
      EntryType.expense,
      amount,
      'card',
      installments: installments,
    );

Entry _pay(String id, DateTime on, int amount) =>
    entryOf(id, on, EntryType.transfer, amount, 'bank', to: 'card');

CardSummary _summary(Ledger ledger) => CardSummary.of(
  ledger.account('card'),
  book: LedgerCards(ledger),
  today: ledger.today,
);

void main() {
  test('paid, the card moves on to what is spent since, and that is asked '
      'on the next close', () {
    final entries = [
      _spend('dinner', day(2026, 12, 1), 5000),
      _pay('paid', day(2026, 12, 23), 5000),
      _spend('shoes', day(2026, 12, 28), 3149),
    ];
    final now = _summary(_at(day(2027, 1, 1), entries));
    expect((now.settled, now.owed, now.notBilled), (true, 0, 3149));
    expect((now.nextStart, now.nextClose), (day(2026, 12, 8), day(2027, 1, 7)));
    // Still open on the closing day itself.
    expect(_summary(_at(day(2027, 1, 7), entries)).notBilled, 3149);
    final next = _summary(_at(day(2027, 1, 8), entries));
    expect((next.settled, next.owed, next.notBilled), (false, 3149, 0));
  });

  test('this cycle\'s instalment is in it, and what was paid beyond the '
      'last statement is taken off', () {
    final entries = [
      _spend('dinner', day(2026, 12, 1), 5000),
      _spend('tv', day(2026, 12, 20), 3000, installments: 3),
      _spend('shoes', day(2026, 12, 21), 700),
      _pay('paid', day(2026, 12, 23), 5200),
    ];
    final now = _summary(_at(day(2027, 1, 1), entries));
    expect(
      (now.spentSince, now.instalments, now.overpaid, now.notBilled),
      (700, 1000, 200, 1500),
    );
    expect(_summary(_at(day(2027, 1, 8), entries)).owed, 1500);
  });

  test('on any day, with instalments, refunds and payments of any size, '
      '應繳 and 未出帳 together are what the next statement asks', () {
    for (var seed = 0; seed < 300; seed++) {
      final random = Random(seed);
      final first = day(2026, 1, 1);
      DateTime on() => first.add(Duration(days: random.nextInt(200)));
      final card = Account(
        'card',
        '卡',
        AccountKind.card,
        0,
        closingDay: 1 + random.nextInt(31),
        dueDay: 1 + random.nextInt(28),
      );
      final entries = <Entry>[];
      for (var i = 0; i < 12; i++) {
        final bought = _spend(
          's$i',
          on(),
          1 + random.nextInt(9000),
          installments: random.nextBool() ? 0 : 2 + random.nextInt(11),
        );
        entries.add(bought);
        if (random.nextInt(4) == 0) {
          entries.add(
            entryOf(
              'r$i',
              bought.date.add(Duration(days: random.nextInt(40))),
              EntryType.income,
              1 + random.nextInt(bought.amount),
              'card',
              refundOf: bought.id,
            ),
          );
        }
        if (random.nextInt(3) == 0) {
          entries.add(_pay('p$i', on(), 1 + random.nextInt(9000)));
        }
      }
      // Nothing comes after the day looked at.
      final today = first.add(const Duration(days: 245));
      final now = _summary(_at(today, entries, card: card));
      final asked = _summary(
        _at(now.nextClose.add(const Duration(days: 1)), entries, card: card),
      ).owed;
      expect(
        max(0, now.owed + now.notBilled),
        asked,
        reason: 'seed $seed, closing on ${card.closingDay}',
      );
      expect(
        now.spentSince + now.instalments - now.overpaid,
        now.notBilled,
        reason: 'seed $seed',
      );
    }
  });
}
