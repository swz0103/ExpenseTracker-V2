// D144 and D145 as properties: with the person's count and each
// repayment saying its period, the count is the truth whatever the
// payments did, and 每月約 is the bank's.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:ledger_loans/src/calc/loan_count.dart';
import 'package:ledger_loans/src/calc/loan_plan.dart';
import 'package:ledger_loans/src/calc/loan_progress.dart';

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

  group('what the page shows of the plan (review 158, R158-8)', () {
    LoanProgress at({
      DateTime? start,
      LoanRepay repay = LoanRepay.even,
      int? months = 12,
      int owed = 90000,
    }) => LoanProgress(
      owed: owed,
      rate: 0,
      months: months,
      repay: repay,
      start: start,
      today: _plus(due(0), 3),
      paid: [(day: due(0), amount: 10000)],
      borrowed: 120000,
    );

    test('before a count: the loan as taken out', () {
      final none = at();
      expect(none.counted, isFalse);
      expect(none.plan, isNull);
      expect(
        none.shownPlan,
        loanPlan(amount: 120000, rate: 0, months: 12, repay: LoanRepay.even),
      );
      expect(none.shownPayment, 10000);
      final principal = at(repay: LoanRepay.principal);
      expect(principal.shownPayment, principal.shownPlan!.first);
    });

    test('with a count: the plan from here, and for 本金平均 the period a '
        'repayment now pays', () {
      final counted = at(start: _start);
      expect(counted.shownPlan, counted.plan);
      expect(counted.shownPayment, counted.plan!.first);
      final principal = at(start: _start, repay: LoanRepay.principal);
      expect(principal.shownPlan, principal.plan);
      expect(principal.shownPayment, principal.thisPeriod!.payment);
    });

    test('with no term there is nothing to show', () {
      expect(at(months: null).shownPlan, isNull);
      expect(at(months: null).shownPayment, isNull);
      expect(at(start: _start, months: null).shownPayment, isNull);
    });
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
      var wholeSplit = false;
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
      final unmarked = <LoanUnmarked>[];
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
          // The bank changes the rate. A shortened term keeps its payment
          // and its shortening, now the loan's months (review 84, 1);
          // any other works the months left out again.
          final was = progress(due(i));
          if (was.shortened) months = was.term!;
          rate = rng.nextInt(400);
          rateChanged = true;
        }
        final period = bank(balance, i).first;
        final pattern = rng.nextInt(7);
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
        } else if (pattern == 3 && rng.nextInt(3) == 0) {
          // A payment booked whole in two transfers that say no period
          // (review 84, 6): one period. What is owed as the bank has it
          // is estimated with a month's interest in each part, so the
          // plan is not checked against the bank's after one.
          anyWhole = true;
          wholeSplit = true;
          final first = period.payment * (3 + rng.nextInt(5)) ~/ 10;
          for (final (on, amount) in [
            (day, first),
            (_plus(day, 3), period.payment - first),
          ]) {
            whole.add((day: on, amount: amount));
            unmarked.add((day: on, amount: amount, whole: true));
          }
          owed -= period.payment;
          balance -= period.principal;
        } else if (pattern == 3) {
          // Split in two, said or not (review 84, 5 and 6): one period.
          final first = period.principal * (3 + rng.nextInt(5)) ~/ 10;
          final said = rng.nextBool();
          for (final (on, amount) in [
            (day, first),
            (_plus(day, 3), period.principal - first),
          ]) {
            paid.add((day: on, amount: amount));
            if (said) {
              marks.add((day: on, period: i + 1));
            } else {
              unmarked.add((day: on, amount: amount, whole: false));
            }
          }
          owed -= period.principal;
          balance -= period.principal;
        } else if (pattern == 6 && months - i >= 4 && balance > 0) {
          // 一般還款 of two periods at once (review 84, 4): the period it
          // says is the last it pays.
          final next = bank(period.balance, i + 1).first;
          final principal = period.principal + next.principal;
          // The kernel reads two in full where its schedule is the bank's.
          expect(
            progress(day).periodsCoveredBy(principal),
            inInclusiveRange(1, 3),
          );
          paid.add((day: day, amount: principal));
          marks.add((day: day, period: i + 2));
          owed -= principal;
          balance -= principal;
          i++;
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
            // A 降低月付金 over a shortened term keeps the shortening as
            // the loan's months (review 84, 1).
            if (kind == LoanPrepay.lower && before.shortened) {
              months = before.term!;
            }
            choice = after;
            keep = after!.keep;
          }
        } else {
          paid.add((day: day, amount: period.principal));
          // Said, or not (review 82, 1): a plain 轉帳, an import or a
          // CSV row pays the next period all the same.
          if (rng.nextInt(3) == 0) {
            unmarked.add((day: day, amount: period.principal, whole: false));
          } else {
            marks.add((day: day, period: i + 1));
          }
          owed -= period.principal;
          balance -= period.principal;
          if (rng.nextInt(5) == 0 && balance > 100) {
            // A small extra beside it, saying no period: no period.
            final extra = 1 + rng.nextInt(max(1, period.principal ~/ 50));
            paid.add((day: _plus(day, 1), amount: extra));
            unmarked.add((day: _plus(day, 1), amount: extra, whole: false));
            owed -= extra;
            balance -= extra;
          }
        }
        truth = i + 1;
        last = _plus(day, pattern == 3 ? 3 : 0);
      }
      final today = _plus(last, rng.nextInt(4));
      final now = progress(today);
      _invariants(
        now,
        marks.fold(0, (m, k) => max(m, k.period)),
        'trial $trial',
      );
      expect(now.periodsPaid, truth, reason: 'trial $trial');
      expect(now.nextPeriod, truth + 1);
      expect(
        now.overdue,
        max(0, paymentsMade(_start, today) - truth),
        reason: 'trial $trial',
      );
      if ((rateChanged && anyWhole) || wholeSplit) continue;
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
      var prepaid = false;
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
        paid: [for (final r in book) (day: r.day, amount: r.amount)],
        unmarked: [
          for (final r in book)
            if (r.period == null) (day: r.day, amount: r.amount, whole: false),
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
        if (op < 6 && owed > 60000 && (op != 1 || !prepaid)) {
          // One repayment a month (the count reads those that say none by
          // the month), and one prepayment a loan, so a period's worth
          // stays near the share each paid.
          // The first perhaps on the anchor's own day (review 84, 7),
          // which counts as any after it.
          last = next == 0 && rng.nextBool()
              ? day0
              : DateTime.utc(day0.year, day0.month + next + 1, 10);
          if (op == 1) prepaid = true;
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
          // Edited: the period dropped (but a prepayment's, which says
          // more than a period's worth), or the amount a tenth less.
          final at = rng.nextInt(book.length);
          final r = book[at];
          book[at] = rng.nextBool() && r.amount < 15000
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
        // D151: a repayment that says none settles a period only with a
        // period's worth as the loan stands when it is read, so a share
        // short of it (an amount edited down, a prepayment deleted
        // since) carries instead: never more than the model, never less
        // than a period said.
        final said = book.fold(0, (m, r) => max(m, r.period ?? 0));
        expect(
          progress.periodsPaid,
          lessThanOrEqualTo(model()),
          reason: reason,
        );
        expect(progress.periodsPaid, greaterThanOrEqualTo(min(said, 24)));
        _invariants(progress, said, reason);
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

  group('review 84: 10M at 2% over 240 months, 24 paid by 2022/1/10', () {
    final first = DateTime.utc(2020, 1, 10);
    DateTime dueOn(int i) => DateTime.utc(2020, 1 + i, 10);
    final asOf = dueOn(24);
    final bank = loanSchedule(
      amount: 10000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
    )!;
    final owed24 = bank[23].balance;
    LoanProgress at({
      int? owed,
      int rate = 200,
      int months = 240,
      LoanRepay repay = LoanRepay.even,
      DateTime? today,
      LoanAnchor? anchor,
      bool noAnchor = false,
      List<LoanMark> marks = const [],
      List<LoanUnmarked> unmarked = const [],
      List<LoanPayment> paid = const [],
      List<LoanPayment> whole = const [],
      LoanPrepayChoice? prepay,
    }) => LoanProgress(
      owed: owed ?? owed24,
      rate: rate,
      months: months,
      repay: repay,
      start: first,
      today: today ?? DateTime.utc(2022, 2, 20),
      anchor: noAnchor ? null : anchor ?? (periods: 24, asOf: asOf),
      marks: marks,
      unmarked: unmarked,
      paid: paid,
      whole: whole,
      borrowed: 10000000,
      prepay: prepay,
    );

    test('R84-1: a shortened term holds through a rate edit and a later '
        '降低月付金', () {
      final base = at();
      final keep = base.thisPeriod!.payment;
      final day = dueOn(25);
      final choice = base.prepayChoice(LoanPrepay.shorten, day)!;
      expect(choice.keep, keep);
      const principal = 2000000;
      final mark = <LoanMark>[(day: day, period: 25)];
      final short = at(
        owed: owed24 - principal,
        marks: mark,
        paid: [(day: day, amount: principal)],
        prepay: choice,
      );
      // The term the balance leaves at the payment kept.
      int termAt(int rate) =>
          25 +
          loanSchedule(
            amount: owed24 - principal,
            rate: rate,
            months: 600,
            repay: LoanRepay.even,
            keep: keep,
          )!.length;
      expect(short.term, termAt(200));
      expect(short.term, inInclusiveRange(180, 190));
      expect(short.plan!.first, keep);
      // The rate goes to 2.5%: the form keeps the choice and writes the
      // shortened term as the months; the payment holds, the term grows
      // with what the rate takes.
      final edited = at(
        owed: owed24 - principal,
        rate: 250,
        months: short.term!,
        marks: mark,
        paid: [(day: day, amount: principal)],
        prepay: choice,
      );
      expect((edited.term, edited.plan!.first), (termAt(250), keep));
      expect(edited.term, greaterThan(short.term!));
      expect(edited.term, lessThan(240));
      // A later 降低月付金 of 1M: the months are the shortened term, and
      // the payment is lowered over what is left of it.
      final day2 = dueOn(26);
      final lowered = at(
        owed: owed24 - principal - 1000000 - edited.thisPeriod!.principal,
        rate: 250,
        months: edited.term!,
        marks: [...mark, (day: day2, period: 26)],
        today: DateTime.utc(2022, 3, 20),
        prepay: edited.prepayChoice(LoanPrepay.lower, day2),
      );
      expect(lowered.term, edited.term);
      expect(lowered.schedule!.length, edited.term! - 26);
      expect(lowered.plan!.first, lessThan(keep));
    });

    test('R84-3: without an anchor, a prepayment is one period, not 54', () {
      final paid = <LoanPayment>[
        for (var i = 0; i < 30; i++) (day: dueOn(i), amount: bank[i].principal),
      ];
      final owed30 = bank[29].balance;
      final before = at(
        owed: owed30,
        noAnchor: true,
        paid: paid,
        today: _plus(dueOn(29), 5),
      );
      expect((before.periodsPaid, before.nextPeriod), (30, 31));
      for (final kind in LoanPrepay.values) {
        final day = dueOn(30);
        final principal = before.thisPeriod!.principal + 2000000;
        final after = at(
          owed: owed30 - principal,
          noAnchor: true,
          paid: [...paid, (day: day, amount: principal)],
          marks: [(day: day, period: 31)],
          today: _plus(day, 3),
          prepay: before.prepayChoice(kind, day),
        );
        expect(
          (after.periodsPaid, after.nextPeriod),
          (31, 32),
          reason: '$kind',
        );
        // And the month after, one more.
        final next = after.thisPeriod!.principal;
        final later = at(
          owed: owed30 - principal - next,
          noAnchor: true,
          paid: [
            ...paid,
            (day: day, amount: principal),
            (day: dueOn(31), amount: next),
          ],
          today: _plus(dueOn(31), 3),
          prepay: before.prepayChoice(kind, day),
        );
        expect(later.periodsPaid, 32, reason: '$kind');
      }
    });

    test('R89-1: an old catch-up keeps both its periods once a choice is '
        'made', () {
      // Period 10 missed, then paid with 11 on 11's day; all else on time.
      final paid = <LoanPayment>[
        for (var i = 0; i < 30; i++)
          if (i == 10)
            (day: dueOn(10), amount: bank[9].principal + bank[10].principal)
          else if (i != 9)
            (day: dueOn(i), amount: bank[i].principal),
      ];
      final owed30 = bank[29].balance;
      final today = _plus(dueOn(29), 5);
      final before = at(owed: owed30, noAnchor: true, paid: paid, today: today);
      expect((before.periodsPaid, before.overdue), (30, 0));
      final day = dueOn(30);
      final choice = before.prepayChoice(LoanPrepay.lower, day);
      final withChoice = at(
        owed: owed30,
        noAnchor: true,
        paid: paid,
        today: today,
        prepay: choice,
      );
      expect(withChoice.periodsPaid, 30);
      final principal = before.thisPeriod!.principal + 2000000;
      final after = at(
        owed: owed30 - principal,
        noAnchor: true,
        paid: [...paid, (day: day, amount: principal)],
        marks: [(day: day, period: 31)],
        today: _plus(day, 3),
        prepay: choice,
      );
      expect((after.periodsPaid, after.overdue), (31, 0));
      // Next month's, booked with no period.
      final next = after.thisPeriod!.principal;
      final later = at(
        owed: owed30 - principal - next,
        noAnchor: true,
        paid: [
          ...paid,
          (day: day, amount: principal),
          (day: dueOn(31), amount: next),
        ],
        marks: [(day: day, period: 31)],
        today: _plus(dueOn(31), 3),
        prepay: choice,
      );
      expect((later.periodsPaid, later.overdue), (32, 0));
    });

    test('R89-4, D149: a lump sum with no answer is one period, the rest '
        'lowering what is left', () {
      final paid = <LoanPayment>[
        for (var i = 0; i < 30; i++) (day: dueOn(i), amount: bank[i].principal),
      ];
      final owed30 = bank[29].balance;
      final day = dueOn(30);
      final lump = bank[30].principal + 2000000;
      final imported = at(
        owed: owed30 - lump,
        noAnchor: true,
        paid: [...paid, (day: day, amount: lump)],
        today: _plus(day, 3),
      );
      expect((imported.periodsPaid, imported.overdue), (31, 0));
      // 降低月付金: what is left over the months left.
      final lowered = loanSchedule(
        amount: owed30 - lump,
        rate: 200,
        months: 240 - 31,
        repay: LoanRepay.even,
      )!.first;
      expect(imported.thisPeriod!.payment, closeTo(lowered.payment, 2));
      final later = at(
        owed: owed30 - lump - lowered.principal,
        noAnchor: true,
        paid: [
          ...paid,
          (day: day, amount: lump),
          (day: dueOn(31), amount: lowered.principal),
        ],
        today: _plus(dueOn(31), 3),
      );
      expect((later.periodsPaid, later.overdue), (32, 0));
    });

    test('review 89: random loans with no count of their own, catch-ups, '
        'lump sums with no answer and a later choice, count the truth', () {
      final rng = Random(89);
      var lumps = 0;
      var catchUps = 0;
      for (var trial = 0; trial < 200; trial++) {
        final repay = rng.nextBool() ? LoanRepay.even : LoanRepay.principal;
        final p = 500000 + rng.nextInt(9500000);
        final rate = rng.nextInt(400);
        final months = 120 + rng.nextInt(180);
        int? keep;
        LoanPrepayChoice? choice;
        var balance = p;
        LoanPeriod bankAt(int amount, int from) => loanSchedule(
          amount: amount,
          rate: rate,
          months: keep == null ? months - from : max(months - from, 600),
          repay: repay,
          keep: keep,
        )!.first;
        final paid = <LoanPayment>[];
        final marks = <LoanMark>[];
        LoanProgress progress(DateTime today) => LoanProgress(
          owed: balance,
          rate: rate,
          months: months,
          repay: repay,
          start: dueOn(0),
          today: today,
          marks: marks,
          paid: paid,
          borrowed: p,
          prepay: choice,
        );
        var truth = 0;
        final n = 6 + rng.nextInt(40);
        var i = 0;
        while (i < n && months - i > 4) {
          final period = bankAt(balance, i);
          final pattern = rng.nextInt(12);
          if (i > 0 && pattern == 0) {
            // Missed, then caught up with the next on its day.
            final next = bankAt(period.balance, i + 1);
            final amount = period.principal + next.principal;
            paid.add((day: dueOn(i + 1), amount: amount));
            balance -= amount;
            truth += 2;
            i += 2;
            catchUps++;
            continue;
          }
          if (i > 0 && pattern == 1 && balance > period.principal * 6) {
            // A lump sum with no answer: its period, the rest principal.
            final amount = period.principal * 2 + rng.nextInt(balance ~/ 3);
            paid.add((day: dueOn(i), amount: amount));
            balance -= amount;
            truth++;
            i++;
            lumps++;
            continue;
          }
          if (i > 0 &&
              pattern == 2 &&
              choice == null &&
              balance > period.principal * 6) {
            // A prepayment answered: 縮短年限 or 降低月付金.
            final kind = rng.nextBool() ? LoanPrepay.shorten : LoanPrepay.lower;
            final made = progress(_plus(dueOn(i), -1))
                .prepayChoice(kind, dueOn(i));
            final amount = period.principal * 2 + rng.nextInt(balance ~/ 3);
            paid.add((day: dueOn(i), amount: amount));
            marks.add((day: dueOn(i), period: i + 1));
            balance -= amount;
            choice = made;
            keep = made?.keep;
            truth++;
            i++;
            continue;
          }
          paid.add((day: dueOn(i), amount: period.principal));
          balance -= period.principal;
          truth++;
          i++;
        }
        final today = _plus(dueOn(i - 1), 3);
        final now = progress(today);
        expect(now.periodsPaid, truth, reason: 'trial $trial');
      }
      expect(lumps, greaterThan(50));
      expect(catchUps, greaterThan(50));
    });

    test('R84-4: 一般還款 of two periods steps the count by two', () {
      final base = at(today: DateTime.utc(2022, 6, 20));
      final overdue = base.overdue;
      expect(overdue, greaterThan(2));
      final two = bank[24].principal + bank[25].principal;
      expect(base.prepaidBy(two, base.nextPeriod), isNotNull);
      final n = base.periodsCoveredBy(two);
      expect(n, 2);
      final paid = at(
        owed: owed24 - two,
        today: DateTime.utc(2022, 6, 20),
        marks: [(day: DateTime.utc(2022, 6, 20), period: 24 + n)],
      );
      expect(paid.overdue, overdue - 2);
      expect(base.periodsCoveredBy(1000), 1);
    });

    test('R84-5, R84-6: a small extra is no period; a payment in two '
        'transfers is one, booked whole or not', () {
      final base = at();
      expect(base.paysAPeriod(5000), isFalse);
      expect(base.paysAPeriod((bank[24].principal + 1) ~/ 2), isTrue);
      final day = dueOn(25);
      final extra = at(
        owed: owed24 - 5000,
        unmarked: [(day: day, amount: 5000, whole: false)],
        paid: [(day: day, amount: 5000)],
      );
      expect(extra.periodsPaid, 24);
      final payment = bank[24].payment;
      final halves = [
        (day: day, amount: payment ~/ 2),
        (day: _plus(day, 2), amount: payment - payment ~/ 2),
      ];
      final wholeHalves = at(
        owed: owed24 - payment,
        unmarked: [
          for (final h in halves) (day: h.day, amount: h.amount, whole: true),
        ],
        whole: halves,
      );
      expect(wholeHalves.periodsPaid, 25);
      final principal = bank[24].principal;
      final parts = [
        (day: day, amount: principal * 6 ~/ 10),
        (day: _plus(day, 2), amount: principal - principal * 6 ~/ 10),
      ];
      final split = at(
        owed: owed24 - principal,
        unmarked: [
          for (final p in parts) (day: p.day, amount: p.amount, whole: false),
        ],
        paid: parts,
      );
      expect(split.periodsPaid, 25);
      // Two periods paid at once, said not: two.
      final both = bank[24].principal + bank[25].principal;
      final double = at(
        owed: owed24 - both,
        unmarked: [(day: day, amount: both, whole: false)],
        paid: [(day: day, amount: both)],
      );
      expect(double.periodsPaid, 26);
    });

    test('R84-7: on the anchor\'s day a repayment counts, said or not', () {
      final principal = bank[24].principal;
      final said = at(
        owed: owed24 - principal,
        marks: [(day: asOf, period: 25)],
        paid: [(day: asOf, amount: principal)],
      );
      final plain = at(
        owed: owed24 - principal,
        unmarked: [(day: asOf, amount: principal, whole: false)],
        paid: [(day: asOf, amount: principal)],
      );
      expect((said.periodsPaid, plain.periodsPaid), (25, 25));
    });

    test('R84-8: on a loan paying interest only, principal paid back that '
        'says no period is no period', () {
      final interestOnly = at(
        owed: 900000,
        repay: LoanRepay.interest,
        anchor: (periods: 3, asOf: asOf),
        unmarked: [(day: dueOn(25), amount: 100000, whole: false)],
        paid: [(day: dueOn(25), amount: 100000)],
      );
      // The calendar's count (review 103, 4), the principal adding none.
      final none = at(
        owed: 1000000,
        repay: LoanRepay.interest,
        anchor: (periods: 3, asOf: asOf),
      );
      expect(interestOnly.periodsPaid, none.periodsPaid);
      expect(interestOnly.overdue, 0);
      expect(interestOnly.paysAPeriod(0), isTrue);
      expect(interestOnly.periodsCoveredBy(100000), 1);
    });
  });
  group('the day of the next payment', () {
    // 120,000 at no interest over 12 months, paid from 5 January 2020 on.
    LoanProgress at(
      DateTime today, {
      int owed = 120000,
      DateTime? start,
      bool dated = true,
      LoanAnchor? anchor,
      List<LoanPayment> paid = const [],
      List<LoanMark> marks = const [],
    }) => LoanProgress(
      owed: owed,
      rate: 0,
      months: 12,
      repay: LoanRepay.even,
      start: dated ? (start ?? _start) : null,
      today: today,
      borrowed: 120000,
      anchor: anchor,
      paid: paid,
      marks: marks,
    );

    test('the first, then the one after what is paid', () {
      expect(at(DateTime.utc(2019, 12, 20)).nextPaymentDay, due(0));
      final one = [(day: due(0), amount: 10000)];
      expect(
        at(_plus(due(0), 3), owed: 110000, paid: one).nextPaymentDay,
        due(1),
      );
    });

    test('on the day itself: today until it is paid, then the next', () {
      expect(at(due(0)).nextPaymentDay, due(0));
      expect(
        at(
          due(0),
          owed: 110000,
          paid: [(day: due(0), amount: 10000)],
        ).nextPaymentDay,
        due(1),
      );
    });

    test('one gone by unpaid: the next still to come, never a day past', () {
      expect(at(_plus(due(2), 4)).nextPaymentDay, due(3));
    });

    test('by the person\'s count, past the periods it has', () {
      LoanProgress counted(int periods) => at(
        due(3),
        owed: 120000 - periods * 10000,
        anchor: (periods: periods, asOf: due(3)),
      );
      // Four payment days come by due(3), four paid: the fifth.
      expect(counted(4).nextPaymentDay, due(4));
    });

    test('a loan paid for years before its first payment in the book: the '
        'next day after the count\'s, not years on', () {
      // The book has the loan from its 9th period on, first paid in it on
      // 5 January: that day is the first it knows, not the loan's first.
      final counted = at(
        _plus(due(0), 2),
        owed: 30000,
        anchor: (periods: 9, asOf: due(0)),
      );
      expect(counted.nextPeriod, 10);
      expect(counted.nextPaymentDay, due(1));
      // The 10th paid since, said by its record.
      final since = at(
        _plus(due(1), 2),
        owed: 20000,
        anchor: (periods: 9, asOf: due(0)),
        marks: [(day: due(1), period: 10)],
      );
      expect(since.nextPaymentDay, due(2));
    });

    test('a loan paid on the 31st: a short month\'s last day', () {
      expect(
        at(
          DateTime.utc(2020, 2, 10),
          start: DateTime.utc(2020, 1, 31),
          owed: 110000,
          paid: [(day: DateTime.utc(2020, 1, 31), amount: 10000)],
        ).nextPaymentDay,
        DateTime.utc(2020, 2, 29),
      );
    });

    test('none without a first day, nor once paid off', () {
      expect(at(due(3), dated: false).nextPaymentDay, isNull);
      expect(at(due(3), owed: 0).nextPaymentDay, isNull);
    });
  });
}

/// D151's invariants: the count is never ahead of the payment days come
/// (within half a month) but where a period said backs it, and nothing is
/// overdue below nothing.
void _invariants(LoanProgress progress, int said, String reason) {
  final first = progress.start;
  if (first != null && progress.anchor == null) {
    final due = dueDaysBy(first, progress.today.add(settleAhead));
    expect(
      progress.periodsPaid,
      lessThanOrEqualTo(max(due, said)),
      reason: '$reason: ahead of the calendar',
    );
  }
  expect(progress.overdue, greaterThanOrEqualTo(0), reason: reason);
}

final _epoch = DateTime.utc(2020);
