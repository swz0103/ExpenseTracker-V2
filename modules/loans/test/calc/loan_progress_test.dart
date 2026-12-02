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
    // The months are never cut (review 82, 3): only the payment kept.
    expect(progress.prepayChoice(LoanPrepay.shorten, _start), (
      kind: LoanPrepay.shorten,
      on: _start,
      keep: 10000,
    ));
    expect(progress.prepayChoice(LoanPrepay.lower, _start), (
      kind: LoanPrepay.lower,
      on: _start,
      keep: null,
    ));
    // 70,000 left after a 50,000 prepayment at the 10,000 kept: 7 more
    // months, read off the balance; the term reads 1 + 7.
    final short = LoanProgress(
      owed: 70000,
      rate: 0,
      months: 12,
      repay: LoanRepay.even,
      start: _start,
      today: _start,
      anchor: (periods: 0, asOf: _start),
      marks: [(day: _start, period: 1)],
      prepay: (kind: LoanPrepay.shorten, on: _start, keep: 10000),
    );
    expect(short.schedule!.length, 7);
    expect(short.term, 8);
    expect(short.plan!.last, 10000);
    // Months an earlier version cut too far are passed over (review 82,
    // 2): no last month that takes all.
    final cut = LoanProgress(
      owed: 50000,
      rate: 0,
      months: 9,
      repay: LoanRepay.even,
      start: _start,
      today: _start,
      anchor: (periods: 7, asOf: _start),
      prepay: (kind: LoanPrepay.shorten, on: _start, keep: 10000),
    );
    expect([for (final p in cut.schedule!) p.payment], List.filled(5, 10000));
    expect(cut.periodsPaid, 7);
    expect(
      LoanProgress(
        owed: 50000,
        rate: 0,
        months: 12,
        repay: LoanRepay.principal,
        start: _start,
        today: _start,
        anchor: (periods: 12, asOf: _start),
      ).prepayChoice(LoanPrepay.shorten, _start),
      isNull,
    );
    final none = LoanProgress(
      owed: 1,
      rate: 0,
      months: null,
      repay: LoanRepay.interest,
      start: null,
      today: _epoch,
    );
    expect(none.prepaidBy(5, 1), isNull);
    expect(none.prepayChoice(LoanPrepay.lower, _epoch), isNull);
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
        months: keep == null ? months - from : max(months - from, 600),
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
      final unmarked = <LoanPayment>[];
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
        unmarked: unmarked,
        paid: paid,
        whole: whole,
        prepay: choice,
      );
      var truth = k;
      var last = asOf;
      final n = 1 + rng.nextInt(24);
      for (var i = k; i < k + n && months - i >= 3 && balance > 0; i++) {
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
          // 縮短年限, 降低月付金 or 一般還款 (review 82, 4), which keeps
          // the terms as they are.
          final kind = switch (rng.nextInt(3)) {
            0 => LoanPrepay.shorten,
            1 => LoanPrepay.lower,
            _ => null,
          };
          final before = progress(day);
          expect(before.prepaidBy(principal, i + 1), isNotNull);
          final after = kind == null ? null : before.prepayChoice(kind, day);
          paid.add((day: day, amount: principal));
          marks.add((day: day, period: i + 1));
          owed -= principal;
          balance -= principal;
          if (kind != null) {
            choice = after;
            keep = after!.keep;
          }
        } else {
          paid.add((day: day, amount: period.principal));
          // Said, or not (review 82, 1): a plain 轉帳, an import or a
          // CSV row pays the next period all the same.
          if (rng.nextInt(3) == 0) {
            unmarked.add((day: day, amount: period.principal));
          } else {
            marks.add((day: day, period: i + 1));
          }
          owed -= period.principal;
          balance -= period.principal;
          if (rng.nextInt(5) == 0 && balance > 100) {
            // A small extra beside it, saying no period: no period.
            final extra = 1 + rng.nextInt(max(1, period.principal ~/ 50));
            paid.add((day: _plus(day, 1), amount: extra));
            unmarked.add((day: _plus(day, 1), amount: extra));
            owed -= extra;
            balance -= extra;
          }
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
      if (months - truth < 1 || balance <= 0) continue;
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

  test('review 82: random repayments said and not, small extras, '
      'prepayments of each kind, deleted, edited and undone, count as the '
      'model and never end in a last month that takes all', () {
    final rng = Random(82);
    final day0 = DateTime.utc(2026, 1, 10);
    for (var trial = 0; trial < 300; trial++) {
      // 240,000 over 24 months at 0%, 本金平均: 4 paid, 200,000 owed.
      final book = <({int id, DateTime day, int amount, int? period})>[];
      final gone = <({int id, DateTime day, int amount, int? period})>[];
      LoanPrepayChoice? choice;
      var next = 0;
      var last = day0;
      LoanProgress now() => LoanProgress(
        owed: 200000 - book.fold(0, (sum, r) => sum + r.amount),
        rate: 0,
        months: 24,
        repay: LoanRepay.principal,
        start: DateTime.utc(2025, 9, 10),
        today: DateTime.utc(2032),
        anchor: (periods: 4, asOf: day0),
        marks: [
          for (final r in book)
            if (r.period case final period?) (day: r.day, period: period),
        ],
        unmarked: [
          for (final r in book)
            if (r.period == null) (day: r.day, amount: r.amount),
        ],
        prepay: choice,
      );
      int model() {
        var count = 4;
        for (final r in [...book]..sort((a, b) => a.day.compareTo(b.day))) {
          count = switch (r.period) {
            final p? => max(count, p),
            null when r.amount >= 2000 => count + 1,
            null => count,
          };
        }
        return min(count, 24);
      }

      for (var step = 0; step < 12; step++) {
        final before = now();
        final owed = before.owed!;
        final op = rng.nextInt(10);
        if (op < 6 && owed > 60000) {
          last = _plus(last, 1 + rng.nextInt(20));
          final share = before.thisPeriod!.principal;
          final (amount, said) = switch (op) {
            // A small extra: no period.
            0 => (1 + rng.nextInt(1000), false),
            // A prepayment, answered 縮短年限, 降低月付金 or 一般還款.
            1 => (share + 30000, true),
            _ => (share, rng.nextBool()),
          };
          if (op == 1) {
            final kind = switch (rng.nextInt(3)) {
              0 => LoanPrepay.shorten,
              1 => LoanPrepay.lower,
              _ => null,
            };
            expect(before.prepaidBy(amount, before.nextPeriod), isNotNull);
            if (kind != null) choice = before.prepayChoice(kind, last);
          }
          book.add((
            id: next++,
            day: last,
            amount: amount,
            period: said ? before.nextPeriod : null,
          ));
        } else if (op < 8 && book.isNotEmpty) {
          gone.add(book.removeAt(rng.nextInt(book.length)));
        } else if (op == 8 && book.isNotEmpty) {
          // Edited: the period dropped, or the amount a tenth less.
          final at = rng.nextInt(book.length);
          final r = book[at];
          book[at] = rng.nextBool()
              ? (id: r.id, day: r.day, amount: r.amount, period: null)
              : (
                  id: r.id,
                  day: r.day,
                  amount: r.amount - r.amount ~/ 10,
                  period: r.period,
                );
        } else if (gone.isNotEmpty) {
          // Undone: back from the trash.
          book.add(gone.removeLast());
        }
        final progress = now();
        final reason = 'trial $trial step $step';
        expect(progress.periodsPaid, model(), reason: reason);
        final left = progress.schedule;
        if (left == null) continue;
        expect(
          left.fold(0, (sum, p) => sum + p.principal),
          progress.owed,
          reason: reason,
        );
        final payments = [for (final p in left) p.payment];
        if (progress.shortened) {
          // 縮短年限: the payment kept, until what is owed is paid off.
          expect(payments.reduce(max), lessThanOrEqualTo(choice!.keep!));
          expect(progress.term, progress.periodsPaid + left.length);
        } else {
          // The months left, alike but for what does not divide.
          expect(
            payments.reduce(max) - payments.reduce(min),
            lessThan(left.length),
            reason: reason,
          );
          expect(left.length, 24 - progress.periodsPaid);
        }
      }
    }
  });
}

final _epoch = DateTime.utc(2020);
