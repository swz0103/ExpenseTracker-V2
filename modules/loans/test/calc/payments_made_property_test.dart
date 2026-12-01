// Review 76's probe of paymentsMade, kept as properties (FIX-R52): every
// case the review found wrong, and 3,000 random schedules on which the
// count must be what was paid, with and without the loan's amount.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/calc/loan_plan.dart';

final _start = DateTime.utc(2020, 1, 5);

/// The [i]th payment day of a loan first paid on [_start].
DateTime due(int i) {
  final m = DateTime.utc(_start.year, _start.month + i);
  final last = DateTime.utc(m.year, m.month + 1, 0).day;
  return DateTime.utc(m.year, m.month, min(_start.day, last));
}

typedef Booked = ({
  int made,
  int truth,
  LoanPlan? plan,
  LoanPeriod? period,
  int bank,
  bool lumpSum,
});

/// A book opened after [k] payments (what is owed then its 期初欠款), then
/// [n] payments booked, the `i`th paid [offset] days from its day: at
/// their principal, or whole (interest inside, [whole]) as [actual] has
/// them. The terms last changed on [since]; [borrowed] is the amount
/// taken out, when the book knows it.
Booked book({
  required int p,
  required int rate,
  required int months,
  required LoanRepay repay,
  required int k,
  required int n,
  required int Function(int i) offset,
  List<LoanPeriod>? actual,
  bool whole = false,
  DateTime? since,
  int? borrowed,
}) {
  final s =
      actual ??
      loanSchedule(amount: p, rate: rate, months: months, repay: repay)!;
  var owed = k == 0 ? p : s[k - 1].balance;
  final paid = <LoanPayment>[];
  for (var i = k; i < k + n; i++) {
    final amount = whole ? s[i].payment : s[i].principal;
    paid.add((day: due(i).add(Duration(days: offset(i))), amount: amount));
    owed -= amount;
  }
  final last = paid.map((e) => e.day).reduce((a, b) => a.isAfter(b) ? a : b);
  var today = due(k + n - 1).add(const Duration(days: 14));
  if (today.isBefore(last)) today = last;
  final split = whole ? const <LoanPayment>[] : paid;
  final unsplit = whole ? paid : const <LoanPayment>[];
  final count = loanCount(
    _start,
    today,
    paid: split,
    whole: unsplit,
    terms: (owed: owed, rate: rate, months: months, repay: repay),
    since: since,
    borrowed: borrowed,
  );
  return (
    made: count.made,
    truth: k + n,
    plan: currentLoanPlan(
      owed: owed,
      rate: rate,
      months: months,
      repay: repay,
      start: _start,
      today: today,
      paid: split,
      whole: unsplit,
      since: since,
      borrowed: borrowed,
    ),
    period: currentLoanPeriod(
      owed: owed,
      rate: rate,
      months: months,
      repay: repay,
      start: _start,
      today: today,
      paid: split,
      whole: unsplit,
      since: since,
      borrowed: borrowed,
    ),
    bank: k + n < months ? s[k + n].payment : 0,
    lumpSum: count.lumpSum,
  );
}

/// Whether `shown` is the bank's [bank] to within the few NT$ a schedule
/// worked out again from what is owed rounds differently.
Matcher near(int bank) => inInclusiveRange(bank - 3, bank + 3);

void main() {
  test('R76-1 (A): a first booked payment two days early counts', () {
    for (final repay in [LoanRepay.even, LoanRepay.principal]) {
      for (final borrowed in [null, 1000000]) {
        for (final (n, off) in [(1, -2), (12, -2), (12, 0)]) {
          final r = book(
            p: 1000000,
            rate: 200,
            months: 240,
            repay: repay,
            k: 72,
            n: n,
            offset: (_) => off,
            borrowed: borrowed,
          );
          final why = '$repay $borrowed n$n off$off';
          expect(r.made, r.truth, reason: why);
          expect(r.plan!.first, near(r.bank), reason: why);
          expect(r.period!.payment, near(r.bank), reason: why);
        }
      }
    }
  });

  test('R76-2 (B/C): a rate changed mid-loan counts from the change', () {
    for (final (r1, r2) in [(300, 200), (131, 206)]) {
      const p = 1000000, months = 240, change = 60;
      final first = loanSchedule(
        amount: p,
        rate: r1,
        months: months,
        repay: LoanRepay.even,
      )!;
      final rest = loanSchedule(
        amount: first[change - 1].balance,
        rate: r2,
        months: months - change,
        repay: LoanRepay.even,
      )!;
      final actual = [...first.take(change), ...rest];
      for (final n in [60, 61, 72, 120]) {
        // The new rate typed in a few days before its first payment.
        final r = book(
          p: p,
          rate: r2,
          months: months,
          repay: LoanRepay.even,
          k: 0,
          n: n,
          offset: (_) => 0,
          actual: actual,
          since: due(change).subtract(const Duration(days: 3)),
          borrowed: p,
        );
        expect(r.made, r.truth, reason: '$r1->$r2 after $n');
        expect(r.plan!.first, near(r.bank), reason: '$r1->$r2 after $n');
      }
    }
  });

  test('R76-2: terms changed before the first payment booked change '
      'nothing', () {
    final r = book(
      p: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
      k: 72,
      n: 12,
      offset: (_) => -2,
      since: DateTime.utc(2020, 1, 1),
    );
    expect(r.made, r.truth);
  });

  test('R76-2: a change with no payment since counts the calendar to it, '
      'then leaves the days after it overdue', () {
    final s = loanSchedule(
      amount: 120000,
      rate: 0,
      months: 12,
      repay: LoanRepay.principal,
    )!;
    final paid = [(day: due(0), amount: s[0].principal)];
    LoanOwing terms() =>
        (owed: s[0].balance, rate: 0, months: 12, repay: LoanRepay.principal);
    // Changed on 3/1: the 1/5 and 2/5 payment days count as made.
    expect(
      paymentsMade(
        _start,
        due(2).add(const Duration(days: 20)),
        paid: paid,
        terms: terms(),
        since: DateTime.utc(2020, 3, 1),
      ),
      2,
    );
    expect(
      paymentsOverdue(
        _start,
        due(2).add(const Duration(days: 20)),
        paid: paid,
        terms: terms(),
        since: DateTime.utc(2020, 3, 1),
      ),
      1,
    );
  });

  test('R76-3 (E/F, D143): a lump sum shortens the term, and says so', () {
    const p = 1000000, rate = 200, months = 240;
    final s = loanSchedule(
      amount: p,
      rate: rate,
      months: months,
      repay: LoanRepay.even,
    )!;
    final regular = <LoanPayment>[
      for (var i = 0; i < 12; i++) (day: due(i), amount: s[i].principal),
    ];
    final paid = [
      ...regular,
      (day: due(11).add(const Duration(days: 3)), amount: 200000),
    ];
    final owed = s[11].balance - 200000;
    final today = due(11).add(const Duration(days: 10));
    final count = loanCount(
      _start,
      today,
      paid: paid,
      terms: (owed: owed, rate: rate, months: months, repay: LoanRepay.even),
    );
    expect(count.made, greaterThan(60));
    expect(count.lumpSum, isTrue);
    expect(
      loanPrepaid(
        owed: owed,
        rate: rate,
        months: months,
        repay: LoanRepay.even,
        start: _start,
        today: today,
        paid: paid,
      ),
      isTrue,
    );
    final plan = currentLoanPlan(
      owed: owed,
      rate: rate,
      months: months,
      repay: LoanRepay.even,
      start: _start,
      today: today,
      paid: paid,
    )!;
    // The shortened term's payment, the one the bank keeps (縮短年限).
    expect(plan.first, inInclusiveRange(s[12].payment - 10, s[12].payment));
    // Without the lump sum, nothing is prepaid.
    expect(
      loanPrepaid(
        owed: s[11].balance,
        rate: rate,
        months: months,
        repay: LoanRepay.even,
        start: _start,
        today: today,
        paid: regular,
      ),
      isFalse,
    );
    // Nor is a late payer catching up two months in one payment.
    expect(
      loanCount(
        _start,
        due(2).add(const Duration(days: 15)),
        paid: [
          (day: due(0), amount: 10000),
          (day: due(2).add(const Duration(days: 15)), amount: 20000),
        ],
        terms: (owed: 90000, rate: 0, months: 12, repay: LoanRepay.principal),
      ),
      (made: 3, lumpSum: false),
    );
    expect(
      loanPrepaid(
        owed: 1,
        rate: 0,
        months: null,
        repay: LoanRepay.even,
        start: _start,
        today: today,
      ),
      isFalse,
    );
  });

  test('R76-4 (D): payments booked whole count their principal only', () {
    const p = 1000000, rate = 200, months = 240;
    final s = loanSchedule(
      amount: p,
      rate: rate,
      months: months,
      repay: LoanRepay.even,
    )!;
    for (final n in [12, 60]) {
      final r = book(
        p: p,
        rate: rate,
        months: months,
        repay: LoanRepay.even,
        k: 0,
        n: n,
        offset: (_) => 0,
        whole: true,
        actual: s,
      );
      expect(r.made, r.truth, reason: 'after $n');
    }
    // One beyond its period's payment is a prepayment, all principal.
    final count = loanCount(
      _start,
      due(0).add(const Duration(days: 1)),
      whole: [(day: due(0), amount: 30000)],
      terms: (owed: 90000, rate: 0, months: 12, repay: LoanRepay.principal),
    );
    expect(count, (made: 3, lumpSum: true));
  });

  test('R76-5 (H): a last period paid nine tenths leaves a last plan', () {
    const rate = 0, months = 12;
    final paid = <LoanPayment>[
      for (var i = 0; i < 11; i++) (day: due(i), amount: 10000),
      (day: due(11), amount: 9000),
    ];
    final today = due(11).add(const Duration(days: 1));
    final plan = currentLoanPlan(
      owed: 1000,
      rate: rate,
      months: months,
      repay: LoanRepay.even,
      start: _start,
      today: today,
      paid: paid,
    );
    final period = currentLoanPeriod(
      owed: 1000,
      rate: rate,
      months: months,
      repay: LoanRepay.even,
      start: _start,
      today: today,
      paid: paid,
    );
    expect(plan, (first: 1000, last: 1000, interest: 0));
    expect(period, (payment: 1000, interest: 0, principal: 1000, balance: 0));
    // Paid off, the term is over.
    expect(
      currentLoanPlan(
        owed: 0,
        rate: rate,
        months: months,
        repay: LoanRepay.even,
        start: _start,
        today: today,
        paid: [...paid, (day: today, amount: 1000)],
      ),
      isNull,
    );
  });

  test('R76 (G): random schedules, payments near their days, count what '
      'was paid', () {
    final rng = Random(76);
    final wrong = <String>[];
    for (var t = 0; t < 3000; t++) {
      final months = 12 + rng.nextInt(349);
      final repay = rng.nextBool() ? LoanRepay.even : LoanRepay.principal;
      final p = 100000 + rng.nextInt(9900000);
      final rate = rng.nextInt(401);
      final k = rng.nextInt(months ~/ 2 + 1);
      final n = 1 + rng.nextInt(min(36, months - k));
      final offs = List.generate(months, (_) => rng.nextInt(21) - 10);
      final whole = rng.nextInt(4) == 0;
      for (final borrowed in [null, p]) {
        final r = book(
          p: p,
          rate: rate,
          months: months,
          repay: repay,
          k: k,
          n: n,
          offset: (i) => offs[i],
          whole: whole,
          borrowed: borrowed,
        );
        if (r.made != r.truth) {
          wrong.add(
            'm$months $repay k$k n$n off${offs[k]} rate$rate whole$whole '
            'borrowed$borrowed => made ${r.made} truth ${r.truth}',
          );
        }
      }
    }
    expect(wrong, isEmpty, reason: wrong.take(6).join('\n'));
  });

  test('R76 (G): random rate changes, counted from the day typed in', () {
    final rng = Random(762);
    final wrong = <String>[];
    for (var t = 0; t < 1000; t++) {
      final months = 24 + rng.nextInt(337);
      final p = 100000 + rng.nextInt(9900000);
      final r1 = rng.nextInt(401), r2 = rng.nextInt(401);
      final change = 1 + rng.nextInt(months ~/ 2);
      final first = loanSchedule(
        amount: p,
        rate: r1,
        months: months,
        repay: LoanRepay.even,
      )!;
      final actual = [
        ...first.take(change),
        ...loanSchedule(
          amount: first[change - 1].balance,
          rate: r2,
          months: months - change,
          repay: LoanRepay.even,
        )!,
      ];
      final n = change + rng.nextInt(min(36, months - change));
      final offs = List.generate(months, (_) => rng.nextInt(11) - 5);
      final r = book(
        p: p,
        rate: r2,
        months: months,
        repay: LoanRepay.even,
        k: 0,
        n: n,
        offset: (i) => offs[i],
        actual: actual,
        since: due(change).subtract(const Duration(days: 10)),
        borrowed: p,
      );
      if (r.made != r.truth) {
        wrong.add('m$months $r1->$r2 at $change n$n => ${r.made} ${r.truth}');
      }
    }
    expect(wrong, isEmpty, reason: wrong.take(6).join('\n'));
  });
}
