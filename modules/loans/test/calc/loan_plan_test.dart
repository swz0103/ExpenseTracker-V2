import 'package:ledger_accounts/model/loan_terms.dart';

import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/src/calc/loan_plan.dart';

import '../support/progress.dart';

/// Payments of 10,000 each on [days]: one period's principal of the loans
/// below (120,000 at 0% over 12 months).
List<LoanPayment> tenK(List<DateTime> days) => [
  for (final day in days) (day: day, amount: 10000),
];

/// [paymentsMade] of such a loan first paid on [start], what it owes by
/// [today] being 120,000 less what [paid] (10,000 each when days) paid,
/// of 120,000 taken out (review 76, 1: what tells an early first
/// payment from a late one).
int made(DateTime start, DateTime today, List<Object> paid) {
  final payments = [
    for (final p in paid)
      if (p is DateTime) (day: p, amount: 10000) else p as LoanPayment,
  ];
  final back = payments
      .where((p) => !p.day.isAfter(today))
      .fold(0, (sum, p) => sum + p.amount);
  return paymentsMade(
    start,
    today,
    paid: payments,
    terms: (
      owed: 120000 - back,
      rate: 0,
      months: 12,
      repay: LoanRepay.principal,
    ),
    borrowed: 120000,
  );
}

void main() {
  test('R138-3: one monthly divisor and one longest kept term, named', () {
    // A year's rate in hundredths of a percent, a month of it.
    expect(monthlyRateDivisor, BigInt.from(100 * 100 * 12));
    // Fifty years: the most a shortened term is worked out over.
    expect(longestKeptTerm, 50 * 12);
    // 1,000,000 owed at 2.4% a year is 2,000 a month.
    expect(
      roundedQuotient(
        BigInt.from(1000000) * BigInt.from(240),
        monthlyRateDivisor,
        LoanRounding.halfUp,
      ),
      BigInt.from(2000),
    );
  });

  test('the same each month: a million at 2% over 20 years', () {
    final plan = loanPlan(
      amount: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
    )!;
    // r = 0.02 / 12; payment = 1000000 r / (1 - (1 + r)^-240) = 5058.83
    // -> 5,059 for 239 months. Each month's interest is rounded on its
    // own (the first: 1000000 x 0.02 / 12 = 1666.67 -> 1,667), so after
    // 239 months 5,002 is still owed; the last month pays it with its
    // interest 5002 x 0.02 / 12 = 8.34 -> 8: 5,010.
    expect(plan.first, 5059);
    expect(plan.last, 5010);
    // All that is paid less the loan: 5059 x 239 + 5010 - 1000000.
    expect(plan.interest, 214111);
  });

  test('the same each month: every month of 12,000 at 12% over a year', () {
    final schedule = loanSchedule(
      amount: 12000,
      rate: 1200,
      months: 12,
      repay: LoanRepay.even,
    )!;
    // 1% a month; payment = 120 / (1 - 1.01^-12) = 1066.19 -> 1,066.
    // Interest is 1% of what is owed, rounded: 120.00, 110.54 -> 111,
    // 100.99 -> 101, ...; the last month pays the 1,059 left and its
    // interest 10.59 -> 11.
    expect(schedule, const [
      (payment: 1066, interest: 120, principal: 946, balance: 11054),
      (payment: 1066, interest: 111, principal: 955, balance: 10099),
      (payment: 1066, interest: 101, principal: 965, balance: 9134),
      (payment: 1066, interest: 91, principal: 975, balance: 8159),
      (payment: 1066, interest: 82, principal: 984, balance: 7175),
      (payment: 1066, interest: 72, principal: 994, balance: 6181),
      (payment: 1066, interest: 62, principal: 1004, balance: 5177),
      (payment: 1066, interest: 52, principal: 1014, balance: 4163),
      (payment: 1066, interest: 42, principal: 1024, balance: 3139),
      (payment: 1066, interest: 31, principal: 1035, balance: 2104),
      (payment: 1066, interest: 21, principal: 1045, balance: 1059),
      (payment: 1070, interest: 11, principal: 1059, balance: 0),
    ]);
    // 120 + 111 + 101 + 91 + 82 + 72 + 62 + 52 + 42 + 31 + 21 + 11 = 796.
    expect(
      loanPlan(amount: 12000, rate: 1200, months: 12, repay: LoanRepay.even),
      (first: 1066, last: 1070, interest: 796),
    );
  });

  test('the same each month: a few NT\$ over many months end early', () {
    final schedule = loanSchedule(
      amount: 3,
      rate: 0,
      months: 4,
      repay: LoanRepay.even,
    )!;
    // 3 / 4 = 0.75 -> 1 a month: paid off in three, no month of nothing
    // after.
    expect(schedule.map((p) => p.payment), [1, 1, 1]);
    expect(schedule.map((p) => p.balance), [2, 1, 0]);
  });

  test('a few NT\$ over many months: never a month asking nothing', () {
    // 10 / 30 rounds to 0 a month; at least 1, paid off in ten months.
    for (final repay in [LoanRepay.even, LoanRepay.principal]) {
      final schedule = loanSchedule(
        amount: 10,
        rate: 0,
        months: 30,
        repay: repay,
      )!;
      expect(
        schedule.map((p) => p.payment),
        List.filled(10, 1),
        reason: '$repay',
      );
      expect(schedule.last.balance, 0);
      expect(
        loanFirstPeriod(amount: 10, rate: 0, months: 30, repay: repay),
        schedule.first,
      );
    }
    // With a rate too small to round to any interest, the same.
    final small = loanSchedule(
      amount: 10,
      rate: 1,
      months: 30,
      repay: LoanRepay.even,
    )!;
    expect(small.map((p) => p.payment), List.filled(10, 1));
  });

  test('the same each month at no interest: the last takes the rest', () {
    final schedule = loanSchedule(
      amount: 100000,
      rate: 0,
      months: 3,
      repay: LoanRepay.even,
    )!;
    // 100000 / 3 = 33333.33 -> 33,333 twice; 33,334 is left for the last.
    expect(schedule.map((p) => p.payment), [33333, 33333, 33334]);
  });

  test('the same share of the loan: less each month', () {
    final plan = loanPlan(
      amount: 1200000,
      rate: 300,
      months: 120,
      repay: LoanRepay.principal,
    )!;
    // Share 1200000 / 120 = 10,000; first interest 1200000 x 0.0025 =
    // 3,000; last 10000 x 0.0025 = 25.
    expect(plan.first, 13000);
    expect(plan.last, 10025);
    // 3000 x 121 / 2 = 181,500 (every month's interest is whole).
    expect(plan.interest, 181500);
  });

  test('the same share of the loan: the last month takes the remainder', () {
    final schedule = loanSchedule(
      amount: 1000,
      rate: 1200,
      months: 3,
      repay: LoanRepay.principal,
    )!;
    // Share 1000 ~/ 3 = 333, the 1 left over with the last month: 334.
    // Interest at 1% a month: 10.00, 6.67 -> 7, 3.34 -> 3.
    expect(schedule, const [
      (payment: 343, interest: 10, principal: 333, balance: 667),
      (payment: 340, interest: 7, principal: 333, balance: 334),
      (payment: 337, interest: 3, principal: 334, balance: 0),
    ]);
  });

  test('interest is rounded half up, the one rounding of a loan', () {
    expect(loanInterestRounding, LoanRounding.halfUp);
    // 5 / 2 = 2.5 -> 3 half up, 2 dropped; 7 / 3 = 2.33 -> 2 either way.
    final (five, two, seven, three) = (
      BigInt.from(5),
      BigInt.two,
      BigInt.from(7),
      BigInt.from(3),
    );
    expect(roundedQuotient(five, two, LoanRounding.halfUp), BigInt.from(3));
    expect(roundedQuotient(five, two, LoanRounding.down), BigInt.two);
    expect(roundedQuotient(seven, three, LoanRounding.halfUp), BigInt.two);
    expect(roundedQuotient(seven, three, LoanRounding.down), BigInt.two);
  });

  test('interest only: the loan at the end', () {
    final plan = loanPlan(
      amount: 600000,
      rate: 240,
      months: 12,
      repay: LoanRepay.interest,
    )!;
    // 600000 x 0.024 / 12 = 1,200 a month; x 12 = 14,400.
    expect((plan.first, plan.last, plan.interest), (1200, 601200, 14400));
  });

  test('interest only: the months add up to the exact interest', () {
    final plan = loanPlan(
      amount: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.interest,
    )!;
    // A month is 1000000 x 0.02 / 12 = 1666.67 -> 1,667.
    expect(plan.first, 1667);
    // 240 months: 1000000 x 0.02 x 20 = 400,000 exactly (not 1667 x 240
    // = 400,080).
    expect(plan.interest, 400000);
    // 239 months: 398,333.33 -> 398,333; the last month's interest is
    // 400,000 - 398,333 = 1,667, paid with the loan: 1,001,667.
    expect(plan.last, 1001667);
  });

  test('interest only: the last month takes what rounding left over', () {
    final plan = loanPlan(
      amount: 10000,
      rate: 100,
      months: 3,
      repay: LoanRepay.interest,
    )!;
    // A month is 10000 x 0.01 / 12 = 8.33 -> 8. Three months: 25 exactly.
    // Two months 16.67 -> 17, so the last month pays 25 - 17 = 8 with the
    // loan: 10,008. 8 + 9 + 8 = 25.
    expect((plan.first, plan.last, plan.interest), (8, 10008, 25));
  });

  test('no interest, and nothing to work out while fields are missing', () {
    expect(loanPlan(amount: 1200, rate: 0, months: 12, repay: LoanRepay.even), (
      first: 100,
      last: 100,
      interest: 0,
    ));
    expect(
      loanPlan(amount: 1200, rate: null, months: 12, repay: LoanRepay.interest),
      (first: 0, last: 1200, interest: 0),
    );
    expect(
      loanPlan(amount: null, rate: 200, months: 12, repay: LoanRepay.even),
      isNull,
    );
    expect(
      loanPlan(amount: 1000, rate: 200, months: 0, repay: LoanRepay.even),
      isNull,
    );
    expect(
      loanSchedule(amount: 0, rate: 200, months: 12, repay: LoanRepay.even),
      isNull,
    );
  });

  test('D116: a rate below nothing gives no schedule, whichever the '
      'repayment', () {
    for (final repay in LoanRepay.values) {
      expect(
        loanSchedule(amount: 1200, rate: -1, months: 12, repay: repay),
        isNull,
      );
    }
    expect(
      loanPlan(amount: 1200, rate: -200, months: 12, repay: LoanRepay.even),
      isNull,
    );
  });

  test('a payment that would end the loan early pays no more than is owed '
      '(mutation review 11)', () {
    final schedule = loanSchedule(
      amount: 15,
      rate: 0,
      months: 10,
      repay: LoanRepay.even,
    )!;
    // 15 / 10 = 1.5 -> a payment of 2: the eighth month pays the 1 left,
    // never below nothing owed, and the schedule ends there.
    expect(schedule.length, 8);
    expect(schedule[6], (payment: 2, interest: 0, principal: 2, balance: 1));
    expect(schedule[7], (payment: 1, interest: 0, principal: 1, balance: 0));
  });

  group('the current period (review 53, 2)', () {
    test('months gone from the first payment', () {
      final start = DateTime.utc(2026, 1, 15);
      expect(monthsGone(start, DateTime.utc(2026, 1, 10)), 0);
      expect(monthsGone(start, DateTime.utc(2026, 1, 15)), 0);
      // 14 February is a day short of a whole month.
      expect(monthsGone(start, DateTime.utc(2026, 2, 14)), 0);
      expect(monthsGone(start, DateTime.utc(2026, 2, 15)), 1);
      expect(monthsGone(start, DateTime.utc(2027, 1, 20)), 12);
      expect(monthsGone(start, DateTime.utc(2025, 12, 1)), 0);
    });

    test('what is owed now over the months left (probe P3)', () {
      final start = DateTime.utc(2021, 10, 1);
      // 1,200,000 at 2.5% over 120 months, five years gone, 600,000
      // repaid early: 600,000 over the 60 months left is 10,648 a month.
      expect(
        currentLoanPlan(
          owed: 600000,
          rate: 250,
          months: 120,
          repay: LoanRepay.even,
          start: start,
          today: DateTime.utc(2026, 10, 1),
        )!.first,
        loanPlan(
          amount: 600000,
          rate: 250,
          months: 60,
          repay: LoanRepay.even,
        )!.first,
      );
      expect(
        loanPlan(
          amount: 600000,
          rate: 250,
          months: 60,
          repay: LoanRepay.even,
        )!.first,
        10648,
      );
      // 本金平均攤還 in month 61: owed 600,000, 60 months left:
      // 600,000 / 60 = 10,000 principal + 600,000 * 2.5% / 12 = 1,250.
      expect(
        currentLoanPlan(
          owed: 600000,
          rate: 250,
          months: 120,
          repay: LoanRepay.principal,
          start: start,
          today: DateTime.utc(2026, 10, 1),
        )!.first,
        11250,
      );
      // A rate change to 3%: what is still owed over the months left,
      // not the original loan again.
      expect(
        currentLoanPlan(
          owed: 600000,
          rate: 300,
          months: 120,
          repay: LoanRepay.even,
          start: start,
          today: DateTime.utc(2026, 10, 1),
        )!.first,
        loanPlan(
          amount: 600000,
          rate: 300,
          months: 60,
          repay: LoanRepay.even,
        )!.first,
      );
      // No start, or the term over: none.
      expect(
        currentLoanPlan(
          owed: 1,
          rate: 0,
          months: 12,
          repay: LoanRepay.even,
          start: null,
          today: DateTime.utc(2026, 10, 1),
        ),
        isNull,
      );
      expect(
        currentLoanPlan(
          owed: 1,
          rate: 0,
          months: 12,
          repay: LoanRepay.even,
          start: DateTime.utc(2020, 1, 1),
          today: DateTime.utc(2026, 10, 1),
        ),
        isNull,
      );
    });
  });

  test('this month\'s payment split (D131)', () {
    // Before the first payment: month 1 of the loan as taken out.
    final first = currentLoanPeriod(
      owed: 1200000,
      rate: 250,
      months: 120,
      repay: LoanRepay.even,
      start: null,
      today: DateTime.utc(2026, 10, 4),
    )!;
    expect((first.interest, first.principal), (2500, 8812));
    // A year in, on what is still owed over the 108 months left.
    final later = currentLoanPeriod(
      owed: 1000000,
      rate: 250,
      months: 120,
      repay: LoanRepay.principal,
      start: DateTime.utc(2025, 10, 4),
      today: DateTime.utc(2026, 10, 4),
    )!;
    // 1,000,000 * 2.5% / 12 = 2,083.3 -> 2,083; 1,000,000 / 108 = 9,259.
    expect((later.interest, later.principal), (2083, 9259));
    expect(
      currentLoanPeriod(
        owed: 1,
        rate: 0,
        months: null,
        repay: LoanRepay.even,
        start: null,
        today: DateTime.utc(2026, 10, 4),
      ),
      isNull,
    );
  });

  // Review 62, 1: the months left count the payments booked, so this
  // period's payment, made on its day or early, is not counted twice.
  // 120,000 at 0% over 12 months, 本金平均攤還, first paid on 1/5.
  group('months left after this period\'s payment (review 62, 1)', () {
    final start = DateTime.utc(2026, 1, 5);
    LoanPeriod? at(int owed, DateTime today, List<DateTime> days) =>
        currentLoanPeriod(
          owed: owed,
          rate: 0,
          months: 12,
          repay: LoanRepay.principal,
          start: start,
          today: today,
          paid: tenK(days),
        );
    test('on the due day, before paying the 2nd: 10,000', () {
      expect(at(110000, DateTime.utc(2026, 2, 5), [start])!.principal, 10000);
    });
    test('on the due day, once the 2nd is paid: the 3rd, 10,000', () {
      expect(
        at(100000, DateTime.utc(2026, 2, 5), [
          start,
          DateTime.utc(2026, 2, 5),
        ])!.principal,
        10000,
      );
    });
    test('paying the 2nd three days early: 10,000', () {
      expect(at(110000, DateTime.utc(2026, 2, 2), [start])!.principal, 10000);
    });
    test('the 2nd paid early, then the 3rd: 10,000', () {
      expect(
        at(100000, DateTime.utc(2026, 2, 3), [
          start,
          DateTime.utc(2026, 2, 2),
        ])!.principal,
        10000,
      );
    });
    test('after paying the 1st, 每月約 for the rest of January: 10,000', () {
      expect(
        currentLoanPlan(
          owed: 110000,
          rate: 0,
          months: 12,
          repay: LoanRepay.principal,
          start: start,
          today: DateTime.utc(2026, 1, 20),
          paid: tenK([start]),
        )!.first,
        10000,
      );
    });
    test('before the first payment: the whole term', () {
      expect(at(120000, DateTime.utc(2026, 1, 3), [])!.principal, 10000);
      expect(paymentsMade(start, DateTime.utc(2026, 1, 5)), 0);
      expect(made(start, DateTime.utc(2026, 1, 5), [start]), 1);
    });
    test('a payment dated ahead does not count yet', () {
      expect(
        made(start, DateTime.utc(2026, 2, 2), [
          start,
          DateTime.utc(2026, 2, 5),
        ]),
        1,
      );
    });
    test('a day past the month\'s end is its last day', () {
      final end = DateTime.utc(2026, 1, 31);
      // February has no 31st: 2/28 is its day, so on it one is made.
      expect(made(end, DateTime.utc(2026, 2, 28), [end]), 1);
      expect(
        made(end, DateTime.utc(2026, 3, 1), [end, DateTime.utc(2026, 2, 28)]),
        2,
      );
    });
  });

  // Review 69, 1: a payment booked after its day is that period's, not
  // the next one's as well. 120,000 at 0% over 12 months, 平均攤還,
  // first paid on 1/10; the bank's principal is 10,000 each month.
  group('a payment booked late (review 69, 1)', () {
    DateTime d(int m, int day) => DateTime.utc(2026, m, day);
    LoanPeriod? at(int owed, DateTime today, List<DateTime> days) =>
        currentLoanPeriod(
          owed: owed,
          rate: 0,
          months: 12,
          repay: LoanRepay.even,
          start: d(1, 10),
          today: today,
          paid: tenK(days),
        );
    test('R69-1a: the 2/10 payment booked on 2/20 counts once', () {
      expect(made(d(1, 10), d(2, 25), [d(1, 10), d(2, 20)]), 2);
    });
    test('R69-1b: and still once the day before the next is due', () {
      expect(made(d(1, 10), d(3, 9), [d(1, 10), d(2, 20)]), 2);
    });
    test('R69-1c: the next month, from what is owed, is 10,000', () {
      expect(at(100000, d(2, 25), [d(1, 10), d(2, 20)])!.principal, 10000);
      expect(
        currentLoanPlan(
          owed: 100000,
          rate: 0,
          months: 12,
          repay: LoanRepay.even,
          start: d(1, 10),
          today: d(2, 25),
          paid: tenK([d(1, 10), d(2, 20)]),
        )!.first,
        10000,
      );
    });
    test('R69-1d: overdue and unpaid, the draft is that month\'s 10,000', () {
      expect(made(d(1, 10), d(2, 25), [d(1, 10)]), 1);
      expect(at(110000, d(2, 25), [d(1, 10)])!.principal, 10000);
    });
    test('a late payment, then the next paid early, counts both', () {
      expect(made(d(1, 10), d(3, 5), [d(1, 10), d(2, 20), d(3, 4)]), 3);
      expect(
        at(90000, d(3, 5), [d(1, 10), d(2, 20), d(3, 4)])!.principal,
        10000,
      );
    });
    // By amounts (review 73): a month left unpaid stays owed, overdue.
    test('a month left unpaid before the latest stays overdue', () {
      expect(made(d(1, 10), d(4, 1), [d(1, 10), d(3, 1)]), 2);
      expect(
        paymentsOverdue(
          d(1, 10),
          d(4, 1),
          paid: tenK([d(1, 10), d(3, 1)]),
          terms: (
            owed: 100000,
            rate: 0,
            months: 12,
            repay: LoanRepay.principal,
          ),
        ),
        1,
      );
    });
  });

  // Review 70, 1: a payer late every month is matched period by period,
  // not counted one ahead. First paid on 1/10, every payment on the 11th.
  group('a payer late every month (review 70, 1)', () {
    DateTime d(int m, int day) => DateTime.utc(2026, m, day);
    final start = d(1, 10);
    test('R70-1a: paid 1/11 and 2/11, today 3/9: 2 made', () {
      expect(made(start, d(3, 9), [d(1, 11), d(2, 11)]), 2);
    });
    test('R70-1b: paid 1/11, 2/11, 3/11, today 3/15: 3 made', () {
      expect(made(start, d(3, 15), [d(1, 11), d(2, 11), d(3, 11)]), 3);
    });
    test('R70-1c: 每月約, the draft and the form agree on 10,000', () {
      final late = [d(1, 11), d(2, 11)];
      expect(
        currentLoanPeriod(
          owed: 100000,
          rate: 0,
          months: 12,
          repay: LoanRepay.principal,
          start: start,
          today: d(3, 9),
          paid: tenK(late),
        )?.principal,
        10000,
      );
      expect(
        currentLoanPlan(
          owed: 100000,
          rate: 0,
          months: 12,
          repay: LoanRepay.principal,
          start: start,
          today: d(3, 9),
          paid: tenK(late),
        )!.first,
        10000,
      );
    });
    test('R70-1d: one payment split in two transfers counts once', () {
      LoanPayment half(DateTime day) => (day: day, amount: 5000);
      expect(
        made(start, d(2, 15), [d(1, 10), half(d(2, 10)), half(d(2, 12))]),
        2,
      );
      // Whatever the days: two halves weeks apart are still one period.
      expect(
        made(start, d(2, 25), [d(1, 10), half(d(2, 1)), half(d(2, 20))]),
        2,
      );
      // A whole second payment within half a month of the next payment
      // day is that day's period; weeks ahead, it is paid ahead and held
      // until that day (D151).
      expect(made(start, d(3, 2), [d(1, 10), d(2, 10), d(3, 1)]), 3);
      expect(made(start, d(2, 25), [d(1, 10), d(2, 10), d(2, 13)]), 2);
      expect(made(start, d(3, 11), [d(1, 10), d(2, 10), d(2, 13)]), 3);
      // A payment a little short (rounding) still makes its period.
      expect(made(start, d(1, 20), [(day: d(1, 10), amount: 9500)]), 1);
    });
    test('an extra repayment short of a period, then the next on its day', () {
      expect(
        made(start, d(2, 15), [
          d(1, 10),
          (day: d(1, 20), amount: 3000),
          d(2, 10),
        ]),
        2,
      );
    });
    test('the first payment booked months in: the calendar before it', () {
      // 期初欠款 70,000 after four months paid before the book.
      expect(
        paymentsMade(
          start,
          d(5, 12),
          paid: tenK([d(5, 10)]),
          terms: (owed: 70000, rate: 0, months: 12, repay: LoanRepay.principal),
        ),
        5,
      );
    });
    test('control: an on-time payer', () {
      expect(made(start, d(3, 9), [d(1, 10), d(2, 10)]), 2);
    });

    // Every payment made, on time, late, early or split in two: by
    // amounts, the periods counted are what the payments paid back,
    // whatever their days, and never more than one ahead of the calendar.
    test('random schedules: periods made are what was paid back', () {
      final r = Random(7070);
      for (var run = 0; run < 2000; run++) {
        final first = DateTime.utc(
          2025 + r.nextInt(2),
          1 + r.nextInt(12),
          1 + r.nextInt(31),
        );
        final periods = 1 + r.nextInt(24);
        final paid = <LoanPayment>[];
        for (var k = 0; k < periods; k++) {
          final due = DateTime.utc(first.year, first.month + k, 1);
          final last = DateTime.utc(due.year, due.month + 1, 0).day;
          final day = DateTime.utc(
            due.year,
            due.month,
            first.day > last ? last : first.day,
          );
          final at = day.add(Duration(days: r.nextInt(23) - 10));
          if (r.nextInt(4) == 0) {
            paid
              ..add((day: at, amount: 5000))
              ..add((day: at.add(Duration(days: r.nextInt(4))), amount: 5000));
          } else {
            paid.add((day: at, amount: 10000));
          }
        }
        final today = first.add(
          Duration(days: r.nextInt(30 * (periods - 1) + 1)),
        );
        final back = paid
            .where((p) => !p.day.isAfter(today))
            .fold(0, (sum, p) => sum + p.amount);
        final made = paymentsMade(
          first,
          today,
          paid: paid..shuffle(r),
          terms: (
            owed: 10000 * periods - back,
            rate: 0,
            months: periods,
            repay: LoanRepay.principal,
          ),
        );
        final due = paymentsMade(first, today);
        final why = 'first $first today $today paid $paid';
        // With nothing booked yet, the calendar.
        expect(made, back == 0 ? due : back ~/ 10000, reason: why);
        expect(made, lessThanOrEqualTo(due + 1), reason: why);
      }
    });
  });

  // Review 73, 1 and 2: periods counted by amounts, not guessed from
  // days. The first payment is due on 1/10.
  group('payments counted by amounts (review 73)', () {
    DateTime d(int m, int day) => DateTime.utc(2026, m, day);
    final start = d(1, 10);
    test('R73-1a: Jan paid on 1/27, seen on 2/1, is 1 payment', () {
      expect(made(start, d(2, 1), [d(1, 27)]), 1);
    });
    test('R73-1b: every month on the 26th: 3 paid by 4/1', () {
      expect(made(start, d(4, 1), [d(1, 26), d(2, 26), d(3, 26)]), 3);
    });
    test('R73-1c: the loan page figure, 3 paid, 237 left', () {
      final schedule = loanSchedule(
        amount: 1000000,
        rate: 200,
        months: 240,
        repay: LoanRepay.even,
      )!;
      final paid = [
        for (final (i, day) in [d(1, 26), d(2, 26), d(3, 26)].indexed)
          (day: day, amount: schedule[i].principal),
      ];
      final owed = schedule[2].balance;
      final right = loanPlan(
        amount: owed,
        rate: 200,
        months: 237,
        repay: LoanRepay.even,
      )!;
      // 每月約, the 記一筆還款 draft and the account form read the same.
      expect(
        currentLoanPlan(
          owed: owed,
          rate: 200,
          months: 240,
          repay: LoanRepay.even,
          start: start,
          today: d(4, 1),
          paid: paid,
          borrowed: 1000000,
        )!.first,
        right.first,
      );
      expect(
        currentLoanPeriod(
          owed: owed,
          rate: 200,
          months: 240,
          repay: LoanRepay.even,
          start: start,
          today: d(4, 1),
          paid: paid,
          borrowed: 1000000,
        )!.payment,
        right.first,
      );
    });
    test('R73-2a: Jan late (1/24), then Feb early (1/31): 2 by 2/20', () {
      expect(made(start, d(2, 20), [d(1, 24), d(1, 31)]), 2);
    });
    test('R73-2b, D151: Jan on time, then Feb paid weeks ahead (1/15): '
        'held, and settled on its day: 1 by 2/1, 2 by 2/20', () {
      expect(made(start, d(2, 1), [d(1, 10), d(1, 15)]), 1);
      expect(made(start, d(2, 20), [d(1, 10), d(1, 15)]), 2);
      expect(made(start, d(2, 20), [d(1, 10), d(1, 28)]), 2);
    });
    test('R73-2c: a split payment (1/10 + 1/12) is still 1 by 1/20', () {
      expect(
        made(start, d(1, 20), [
          (day: d(1, 10), amount: 5000),
          (day: d(1, 12), amount: 5000),
        ]),
        1,
      );
    });
    test('interest only: the calendar', () {
      expect(
        paymentsMade(
          start,
          d(3, 15),
          paid: tenK([d(1, 10)]),
          terms: (
            owed: 120000,
            rate: 100,
            months: 12,
            repay: LoanRepay.interest,
          ),
        ),
        3,
      );
    });
  });
}
