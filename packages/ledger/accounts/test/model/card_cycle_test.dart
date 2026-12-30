import 'dart:math';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:test/test.dart';

DateTime _on(int month, int day, [int year = 2026]) =>
    DateTime.utc(year, month, day);

const _card = Account('k', '卡', AccountKind.card, 0, closingDay: 20, dueDay: 5);

const _week = Duration(days: 7);

/// [_card] billed on the 25th, due the 10th, from the close of [from] on,
/// with [closes] moved.
Account _changed([
  Map<DateTime, DateTime> closes = const {},
  BusinessDate? from,
]) => Account(
  'k',
  '卡',
  AccountKind.card,
  0,
  closingDay: 25,
  dueDay: 10,
  closes: closes,
  history: [
    CardScheduleChange(
      until: from ?? BusinessDate(2026, 9, 25),
      closingDay: 20,
      dueDay: 5,
    ),
  ],
);

Entry _bought(int amount, DateTime day, {int installments = 1}) => Entry(
  id: 'p',
  date: day,
  type: EntryType.expense,
  amount: amount,
  account: 'k',
  category: '購物',
  installments: installments,
);

Entry _refund(String id, int amount, DateTime day) => Entry(
  id: id,
  date: day,
  type: EntryType.income,
  amount: amount,
  account: 'k',
  category: '購物',
  refundOf: 'p',
);

void main() {
  group('a statement', () {
    const billing = ScheduleBilling();

    test('runs from the day after one close to the next, its last day '
        'counted', () {
      final september = (_on(8, 21), _on(9, 20), _on(10, 5));
      expect(billing.statementOf(_card, _on(8, 21)), september);
      expect(billing.statementOf(_card, _on(9, 20)), september);
      expect(billing.closedBy(_card, _on(9, 20)), september);
      expect(billing.closedBy(_card, _on(10, 19)), september);
      expect(billing.billingDays(_card), (closing: 20, due: 5));
    });

    test('closes on the day it is moved to, a week at most and never past '
        'another close', () {
      final moved = _card.closesMoved(_on(9, 20), _on(9, 18))!;
      expect(moved, {_on(9, 20): _on(9, 18)});
      final card = _card.copyWith(closes: moved);
      expect(billing.statementOf(card, _on(9, 19)).$1, _on(9, 19));
      expect(billing.statementOf(card, _on(9, 18)).$2, _on(9, 18));
      expect(_card.closesMoved(_on(9, 20), _on(9, 28)), isNull);
      expect(_card.closeMoveRange(_on(9, 20)), (_on(9, 13), _on(9, 27)));
      expect(card.closesMoved(_on(9, 20), _on(9, 20)), isEmpty);
    });
  });

  group('new billing days', () {
    const billing = ScheduleBilling();

    test('hold from their first close; the statements before keep the '
        'earlier ones', () {
      expect(billing.billingDays(_changed(), close: _on(8, 20)), (
        closing: 20,
        due: 5,
      ));
      expect(billing.billingDays(_changed(), close: _on(9, 25)), (
        closing: 25,
        due: 10,
      ));
    });

    test('take the statement under way into their first close, due when it '
        'is', () {
      final joined = _changed().closesJoinedInto(_on(9, 15), _on(9, 25), _week);
      expect(joined, {_on(9, 20): _on(9, 25)});
      final card = _changed(joined!);
      expect(billing.statementOf(card, _on(9, 21)), (
        _on(8, 21),
        _on(9, 25),
        _on(10, 10),
      ));
      // Joined already: the same again, its own close not among the moves.
      expect(card.closesJoinedInto(_on(9, 15), _on(9, 25), _week), joined);
    });

    test('take one just as far from them as may be', () {
      // 9/20 to 9/25 is five days.
      expect(
        _changed().closesJoinedInto(
          _on(9, 15),
          _on(9, 25),
          const Duration(days: 5),
        ),
        {_on(9, 20): _on(9, 25)},
      );
    });

    test('leave a statement closed, or too far from them, as it was', () {
      expect(
        _changed().closesJoinedInto(_on(9, 21), _on(9, 25), _week),
        isNull,
      );
      expect(
        _changed().closesJoinedInto(
          _on(9, 15),
          _on(9, 25),
          const Duration(days: 4),
        ),
        isNull,
      );
    });

    test('joined statements moved together stay one, due on the new days', () {
      final card = _changed({_on(9, 20): _on(9, 24), _on(9, 25): _on(9, 24)});
      expect(billing.statementOf(card, _on(9, 21)), (
        _on(8, 21),
        _on(9, 24),
        _on(10, 10),
      ));
      expect(card.latestJoined(_on(9, 20)), _on(9, 25));
    });

    test('changed twice in a week, both old closes join the last days', () {
      final card = Account(
        'k',
        '卡',
        AccountKind.card,
        0,
        closingDay: 25,
        dueDay: 10,
        history: [
          CardScheduleChange(
            until: BusinessDate(2026, 9, 23),
            closingDay: 20,
            dueDay: 5,
          ),
          CardScheduleChange(
            until: BusinessDate(2026, 9, 25),
            closingDay: 23,
            dueDay: 8,
          ),
        ],
        closes: {_on(9, 20): _on(9, 25), _on(9, 23): _on(9, 25)},
      );
      expect(billing.statementOf(card, _on(9, 10)), (
        _on(8, 21),
        _on(9, 25),
        _on(10, 10),
      ));
    });

    test('replaced before they came: what they joined goes, other moves '
        'stay', () {
      final holiday = {_on(8, 20): _on(8, 18)};
      expect(
        _changed({
          ...holiday,
          _on(9, 20): _on(9, 25),
          // A close the schedule has none of.
          _on(7, 19): _on(7, 17),
        }).closesWithout(_on(9, 25)),
        holiday,
      );
      expect(
        _changed({...holiday, _on(9, 20): _on(9, 24), _on(9, 25): _on(9, 24)})
            .closesWithout(_on(9, 25)),
        holiday,
      );
    });

    test('a change the schedule cannot hold is left out', () {
      // Takes effect on the 24th, no close of the 25th's.
      final card = _changed(const {}, BusinessDate(2026, 9, 24));
      expect(card.schedule.history, isEmpty);
      expect(billing.statementOf(card, _on(9, 21)), (
        _on(8, 26),
        _on(9, 25),
        _on(10, 10),
      ));
    });
  });

  group('instalments', () {
    test('split evenly, what is left over in the first', () {
      expect(installmentAmounts(1000, 3), [334, 333, 333]);
      expect(installmentAmounts(1001, 2), [501, 500]);
      expect(installmentAmounts(1000, 1), [1000]);
    });

    test('are billed one a statement', () {
      final bought = _bought(1000, _on(9, 10), installments: 3);
      expect(_card.billingSteps(bought), [
        (_on(9, 20), 334),
        (_on(10, 20), 333),
        (_on(11, 20), 333),
      ]);
      expect(_card.billedPeriods(bought, _on(9, 19)), 0);
      expect(_card.billedPeriods(bought, _on(10, 20)), 2);
      expect(
        const ScheduleBilling().billedPeriods(_card, bought, _on(10, 20)),
        2,
      );
      expect(_card.billed(bought, _on(10, 20)), 667);
      expect(_card.stillToBill(bought, const [], _on(10, 20)), 333);
      // The first holds what is left over, those after it do not.
      expect(_card.nextBilled(bought, const [], _on(9, 19)), 334);
      expect(_card.nextBilled(bought, const [], _on(9, 20)), 333);
      expect(_card.nextBilled(bought, const [], _on(11, 20)), 0);
    });

    test('a purchase at once is billed by its statement', () {
      final bought = _bought(1000, _on(9, 10));
      expect(_card.billedPeriods(bought, _on(9, 19)), 0);
      expect(_card.billedPeriods(bought, _on(9, 20)), 1);
      expect(_card.billed(bought, _on(9, 10)), 1000);
      // One not marked as bought in parts has none to count.
      final plain = _bought(1000, _on(9, 10), installments: 0);
      expect(_card.billedPeriods(plain, _on(12, 31)), 0);
    });

    test('a refund of all of it leaves nothing to bill, and changes come to '
        'nothing', () {
      final bought = _bought(900, _on(9, 10), installments: 3);
      final back = _refund('r', 900, _on(9, 25));
      final changes = _card.cancelledBy(back, bought, [back]);
      expect(changes.fold(0, (sum, c) => sum + c.$2), 0);
      expect(_card.stillToBill(bought, [back], _on(9, 25)), 0);
      expect(_card.nextBilled(bought, [back], _on(9, 25)), 0);
      // Not yet given back the day before.
      expect(_card.stillToBill(bought, [back], _on(9, 24)), 600);
    });

    test('a refund kept on another account cancels none', () {
      final bought = _bought(900, _on(9, 10), installments: 3);
      final cash = Entry(
        id: 'r',
        date: _on(9, 25),
        type: EntryType.income,
        amount: 900,
        account: 'cash',
        category: '購物',
        refundOf: 'p',
      );
      expect(_card.cancelledBy(cash, bought, [cash]), isEmpty);
      expect(_card.stillToBill(bought, [cash], _on(9, 25)), 600);
    });
  });

  // A purchase in instalments, as dated steps, bills exactly what the
  // statement rules say it has billed by any day: the steps are what the
  // balances are worked out from, so they must never differ.
  test('the steps up to a day add up to what was billed by then', () {
    final r = Random(5);
    final cards = [
      const Account('k1', '卡', AccountKind.card, 0, closingDay: 20, dueDay: 5),
      const Account('k2', '卡', AccountKind.card, 0, closingDay: 31, dueDay: 15),
      Account(
        'k3',
        '卡',
        AccountKind.card,
        0,
        closingDay: 5,
        dueDay: 25,
        closes: {DateTime.utc(2026, 3, 5): DateTime.utc(2026, 3, 3)},
      ),
    ];
    var checked = 0;
    for (var i = 0; i < 300; i++) {
      final card = cards[r.nextInt(cards.length)];
      final e = Entry(
        id: 'e$i',
        date: DateTime.utc(2025, 1 + r.nextInt(24), 1 + r.nextInt(28)),
        type: EntryType.expense,
        amount: 100 + r.nextInt(99900),
        account: card.id,
        category: '購物',
        installments: 2 + r.nextInt(23),
      );
      final steps = card.billingSteps(e);
      expect(steps, hasLength(e.installments));
      expect(steps.fold(0, (s, x) => s + x.$2), e.amount);
      for (var d = 0; d < 40; d++) {
        final at = e.date.add(Duration(days: r.nextInt(800) - 30));
        final summed = steps
            .where((s) => !s.$1.isAfter(at))
            .fold(0, (s, x) => s + x.$2);
        expect(summed, card.billed(e, at), reason: '${e.id} at $at');
        checked++;
      }
    }
    expect(checked, 12000);
  });
}
