// D144 and D145 as properties: with the person's count and each
// repayment saying its period, the count is the truth whatever the
// payments did, and 每月約 is the bank's.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/calc/loan_plan.dart';
import 'package:ledger_loans/calc/loan_progress.dart';

final _start = DateTime.utc(2020, 1, 5);

/// The [i]th payment day of a loan first paid on [_start].
DateTime due(int i) {
  final m = DateTime.utc(_start.year, _start.month + i);
  final last = DateTime.utc(m.year, m.month + 1, 0).day;
  return DateTime.utc(m.year, m.month, min(_start.day, last));
}

DateTime _plus(DateTime day, int days) => day.add(Duration(days: days));

void main() {
  test('the count is the anchor, or the highest period said since it', () {
    LoanProgress at(DateTime today, {List<LoanMark> marks = const []}) =>
        LoanProgress(
          owed: 100000,
          rate: 0,
          months: 12,
          repay: LoanRepay.even,
          start: _start,
          today: today,
          anchor: (periods: 3, asOf: due(3)),
          marks: marks,
        );
    expect(at(due(3)).periodsPaid, 3);
    // A period said before the anchor's day is the anchor's to count; one
    // dated ahead is not paid yet.
    final marks = <LoanMark>[
      (day: due(1), period: 9),
      (day: due(3), period: 4),
      (day: due(5), period: 6),
    ];
    expect(at(due(4), marks: marks).periodsPaid, 4);
    expect(at(due(4), marks: marks).nextPeriod, 5);
    expect(at(due(5), marks: marks).periodsPaid, 6);
    // Never more than the term.
    expect(at(due(5), marks: [(day: due(5), period: 40)]).periodsPaid, 12);
    // Overdue: the payment days come less the periods paid.
    expect(at(_plus(due(7), 1), marks: marks).overdue, 2);
    expect(
      LoanProgress(
        owed: 1,
        rate: 0,
        months: 12,
        repay: LoanRepay.even,
        start: null,
        today: _epoch,
      ).overdue,
      0,
    );
  });

  test('without an anchor: the inferred count, a said period its floor', () {
    LoanProgress at({List<LoanMark> marks = const [], DateTime? start}) =>
        LoanProgress(
          owed: 90000,
          rate: 0,
          months: 12,
          repay: LoanRepay.even,
          start: start,
          today: _plus(due(0), 3),
          paid: [(day: due(0), amount: 10000)],
          marks: marks,
        );
    expect(at(start: _start).periodsPaid, 1);
    expect(at(start: _start, marks: [(day: due(0), period: 4)]).periodsPaid, 4);
    // No first payment day and no anchor: nothing to count from.
    expect(at().periodsPaid, 0);
    expect(at().plan, isNull);
    expect(at().thisPeriod!.payment, 7500);
    expect(
      LoanProgress(
        owed: 1,
        rate: 0,
        months: null,
        repay: LoanRepay.even,
        start: null,
        today: _epoch,
      ).schedule,
      isNull,
    );
  });

  test('review 78, 3: payments booked whole leave 每月約 the bank\'s', () {
    const p = 1000000, rate = 200, months = 240;
    final s = loanSchedule(
      amount: p,
      rate: rate,
      months: months,
      repay: LoanRepay.even,
    )!;
    final whole = [for (var i = 0; i < 60; i++) (day: due(i), amount: 5059)];
    final progress = LoanProgress(
      owed: p - 60 * 5059,
      rate: rate,
      months: months,
      repay: LoanRepay.even,
      start: _start,
      today: _plus(due(59), 3),
      anchor: (periods: 60, asOf: _plus(due(59), 1)),
      whole: whole,
    );
    expect(
      progress.owedTruly,
      inInclusiveRange(s[59].balance - 60, s[59].balance + 60),
    );
    expect(progress.plan!.first, inInclusiveRange(5056, 5062));
    // Interest only: nothing is estimated.
    expect(
      LoanProgress(
        owed: 5,
        rate: rate,
        months: months,
        repay: LoanRepay.interest,
        start: _start,
        today: due(1),
        whole: whole,
      ).owedTruly,
      5,
    );
  });

  test('D145: a prepayment is one beyond the periods it pays', () {
    final progress = LoanProgress(
      owed: 120000,
      rate: 0,
      months: 12,
      repay: LoanRepay.even,
      start: _start,
      today: _start,
      anchor: (periods: 0, asOf: _start),
    );
    expect(progress.prepaidBy(10000, 1), isNull);
    expect(progress.prepaidBy(10900, 1), isNull);
    expect(progress.prepaidBy(20000, 2), isNull);
    expect(progress.prepaidBy(50000, 1), 40000);
    expect(progress.prepaidBy(50000, 0), 40000);
    // Beyond the schedule, only what is left is asked.
    expect(progress.prepaidBy(140000, 20), 20000);
    final short = progress.afterPrepay(
      LoanPrepay.shorten,
      principal: 50000,
      period: 1,
      day: _start,
    )!;
    // 70,000 left at the 10,000 kept: 7 more months.
    expect(short.months, 8);
    expect(short.choice, (kind: LoanPrepay.shorten, on: _start, keep: 10000));
    final lower = progress.afterPrepay(
      LoanPrepay.lower,
      principal: 50000,
      period: 1,
      day: _start,
    )!;
    expect(lower.months, 12);
    expect(lower.choice.keep, isNull);
    final none = LoanProgress(
      owed: 1,
      rate: 0,
      months: null,
      repay: LoanRepay.interest,
      start: null,
      today: _epoch,
    );
    expect(none.prepaidBy(5, 1), isNull);
    expect(
      none.afterPrepay(LoanPrepay.lower, principal: 1, period: 1, day: _epoch),
      isNull,
    );
  });

  test('D144/D145: random loans with late, early, split, whole and prepaid '
      'payments and rate changes count the truth, and plan the bank\'s', () {
    final rng = Random(144);
    var checkedPlans = 0;
    for (var trial = 0; trial < 1500; trial++) {
      final repay = rng.nextBool() ? LoanRepay.even : LoanRepay.principal;
      final p = 100000 + rng.nextInt(2900000);
      var rate = rng.nextInt(400);
      var months = 24 + rng.nextInt(300);
      int? keep;
      LoanPrepayChoice? choice;
      var rateChanged = false;
      var anyWhole = false;
      List<LoanPeriod> bank(int balance, int from) => loanSchedule(
        amount: balance,
        rate: rate,
        months: months - from,
        repay: repay,
        keep: keep,
      )!;
      var balance = p;
      final k = rng.nextInt(min(60, months - 12));
      for (var i = 0; i < k; i++) {
        balance = bank(balance, i).first.balance;
      }
      final asOf = k == 0
          ? _plus(_start, -20)
          : _plus(due(k - 1), rng.nextInt(10));
      var owed = balance;
      final paid = <LoanPayment>[];
      final whole = <LoanPayment>[];
      final marks = <LoanMark>[
        // Said before the book's count: the anchor wins.
        if (k > 1) (day: due(k - 2), period: k + 5),
      ];
      LoanProgress progress(DateTime today) => LoanProgress(
        owed: owed,
        rate: rate,
        months: months,
        repay: repay,
        start: _start,
        today: today,
        anchor: (periods: k, asOf: asOf),
        marks: marks,
        paid: paid,
        whole: whole,
        prepay: choice,
      );
      var truth = k;
      var last = asOf;
      final n = 1 + rng.nextInt(24);
      for (var i = k; i < k + n && months - i >= 3; i++) {
        if (rng.nextInt(10) == 0) {
          // The bank changes the rate and works the months left out again;
          // the form saves it, which drops a prepayment's choice.
          rate = rng.nextInt(400);
          rateChanged = true;
          keep = null;
          choice = null;
        }
        final period = bank(balance, i).first;
        final pattern = rng.nextInt(6);
        final day = switch (pattern) {
          1 => _plus(due(i), 1 + rng.nextInt(15)),
          2 => _plus(due(i), -1 - rng.nextInt(7)),
          _ => due(i),
        };
        if (pattern == 4) {
          anyWhole = true;
          whole.add((day: day, amount: period.payment));
          marks.add((day: day, period: i + 1));
          owed -= period.payment;
          balance -= period.principal;
        } else if (pattern == 3) {
          final first = period.principal ~/ 2;
          paid
            ..add((day: day, amount: first))
            ..add((day: _plus(day, 3), amount: period.principal - first));
          marks
            ..add((day: day, period: i + 1))
            ..add((day: _plus(day, 3), period: i + 1));
          owed -= period.principal;
          balance -= period.principal;
        } else if (pattern == 5 && balance > period.principal * 4) {
          final principal =
              period.principal * 2 +
              rng.nextInt(balance ~/ 2 - period.principal);
          final kind = rng.nextBool() ? LoanPrepay.shorten : LoanPrepay.lower;
          final before = progress(day);
          expect(before.prepaidBy(principal, i + 1), isNotNull);
          final after = before.afterPrepay(
            kind,
            principal: principal,
            period: i + 1,
            day: day,
          )!;
          paid.add((day: day, amount: principal));
          marks.add((day: day, period: i + 1));
          owed -= principal;
          balance -= principal;
          months = after.months;
          choice = after.choice;
          keep = after.choice.keep;
        } else {
          paid.add((day: day, amount: period.principal));
          marks.add((day: day, period: i + 1));
          owed -= period.principal;
          balance -= period.principal;
        }
        truth = i + 1;
        last = _plus(day, pattern == 3 ? 3 : 0);
      }
      final today = _plus(last, rng.nextInt(4));
      final now = progress(today);
      expect(now.periodsPaid, truth, reason: 'trial $trial');
      expect(now.nextPeriod, truth + 1);
      expect(
        now.overdue,
        max(0, paymentsMade(_start, today) - truth),
        reason: 'trial $trial',
      );
      if (rateChanged && anyWhole) continue;
      if (months - truth < 1) continue;
      checkedPlans++;
      expect(
        now.plan!.first,
        inInclusiveRange(
          bank(balance, truth).first.payment - 3,
          bank(balance, truth).first.payment + 3,
        ),
        reason: 'trial $trial',
      );
    }
    expect(checkedPlans, greaterThan(500));
  });
}

final _epoch = DateTime.utc(2020);
