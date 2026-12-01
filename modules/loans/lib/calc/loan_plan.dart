import 'dart:math' show max, min;

import 'package:core/time/month_arithmetic.dart' show monthIndex;
import 'package:core/time/utc_days.dart' show dayOf;

/// How a loan is paid back: the same each month (本息平均攤還), the same
/// share of the loan each month (本金平均攤還), or only the interest.
enum LoanRepay { even, principal, interest }

/// How a fraction of the smallest unit of money is settled: half and
/// above goes up ([halfUp], 四捨五入), or everything is dropped ([down],
/// 無條件捨去).
enum LoanRounding { halfUp, down }

/// The one rounding of a loan's interest and of its level payment: half
/// up to the whole NT$, as Taiwanese banks do (四捨五入至元). Each month's
/// interest is rounded on its own, so a schedule here matches the bank's
/// month by month and not only in total.
const loanInterestRounding = LoanRounding.halfUp;

/// One month of a loan: what is paid, how much of it is interest and how
/// much pays the loan down, and what is still owed afterwards.
typedef LoanPeriod = ({int payment, int interest, int principal, int balance});

/// What a loan costs as set: the first and last month's payment and the
/// interest over its whole term, in whole NT$.
typedef LoanPlan = ({int first, int last, int interest});

/// [numerator] / [denominator] (both positive or zero over positive) as
/// a whole number, the fraction settled by [rounding].
BigInt roundedQuotient(
  BigInt numerator,
  BigInt denominator,
  LoanRounding rounding,
) => switch (rounding) {
  LoanRounding.down => numerator ~/ denominator,
  LoanRounding.halfUp =>
    (numerator * BigInt.two + denominator) ~/ (denominator * BigInt.two),
};

/// A year's rate in hundredths of a percent, over twelve months, as the
/// divisor of `amount x rate`: 100 x 100 x 12.
final _monthly = BigInt.from(120000);

/// Every month of [amount] borrowed at [rate] (hundredths of a percent a
/// year) over [months], paid back by [repay]: the one schedule every loan
/// figure comes from. Null while something is missing, or for a rate
/// below nothing, which the write rules refuse (D116); a missing rate is
/// no interest.
///
/// Each month's interest is what is still owed x the monthly rate,
/// rounded on its own by [loanInterestRounding].
///
/// * [LoanRepay.even]: the payment is the annuity payment
///   `P r / (1 - (1 + r)^-n)`, rounded once; a month pays down the payment
///   less its interest, and the last month pays off exactly what is left,
///   so its payment differs by what rounding gathered.
/// * [LoanRepay.principal]: each month pays down `amount ~/ months`; what
///   the division leaves over goes with the last month.
/// * [LoanRepay.interest]: each month pays interest only and the last one
///   the loan as well. The rate never changes what is owed, so the months
///   are the steps of the exact interest so far, rounded: they add up to
///   the exact interest of the term.
///
/// All in whole numbers, so no figure depends on floating point.
List<LoanPeriod>? loanSchedule({
  required int? amount,
  required int? rate,
  required int? months,
  required LoanRepay repay,
}) {
  if (amount == null || amount <= 0) return null;
  if (months == null || months <= 0) return null;
  if (rate != null && rate < 0) return null;
  final yearly = BigInt.from(rate ?? 0);
  int interestOn(int owed, [int forMonths = 1]) => roundedQuotient(
    BigInt.from(owed) * yearly * BigInt.from(forMonths),
    _monthly,
    loanInterestRounding,
  ).toInt();

  final level = repay == LoanRepay.even
      ? _levelPayment(amount, yearly, months)
      : 0;
  final share = amount ~/ months;
  final periods = <LoanPeriod>[];
  var owed = amount;
  for (var k = 1; k <= months; k++) {
    final last = k == months;
    final interest = switch (repay) {
      LoanRepay.interest => interestOn(amount, k) - interestOn(amount, k - 1),
      LoanRepay.even || LoanRepay.principal => interestOn(owed),
    };
    final wanted = switch (repay) {
      LoanRepay.interest => 0,
      LoanRepay.principal => share,
      LoanRepay.even => level - interest,
    };
    // Never below nothing nor above what is owed: a loan of a few NT$
    // over many months rounds to a payment that ends it early.
    final principal = last ? owed : wanted.clamp(0, owed);
    owed -= principal;
    periods.add((
      payment: interest + principal,
      interest: interest,
      principal: principal,
      balance: owed,
    ));
  }
  return periods;
}

/// The plan for [amount] borrowed at [rate] (hundredths of a percent a
/// year) over [months], paid back by [repay], read off [loanSchedule];
/// null while something is missing.
LoanPlan? loanPlan({
  required int? amount,
  required int? rate,
  required int? months,
  required LoanRepay repay,
}) {
  final schedule = loanSchedule(
    amount: amount,
    rate: rate,
    months: months,
    repay: repay,
  );
  if (schedule == null) return null;
  var interest = 0;
  for (final period in schedule) {
    interest += period.interest;
  }
  return (
    first: schedule.first.payment,
    last: schedule.last.payment,
    interest: interest,
  );
}

/// The level payment of an equal-payment loan, rounded once:
/// `P r / (1 - (1 + r)^-n)` with `r = yearly / 120000`, which in whole
/// numbers is `P yearly q^n / (120000 (q^n - 120000^n))` for
/// `q = 120000 + yearly`. At no interest it is the even share.
int _levelPayment(int amount, BigInt yearly, int months) {
  final principal = BigInt.from(amount);
  if (yearly == BigInt.zero) {
    return roundedQuotient(
      principal,
      BigInt.from(months),
      loanInterestRounding,
    ).toInt();
  }
  final grown = (_monthly + yearly).pow(months);
  return roundedQuotient(
    principal * yearly * grown,
    _monthly * (grown - _monthly.pow(months)),
    loanInterestRounding,
  ).toInt();
}

/// How many of a loan's monthly payment days, counted from its first
/// payment on [start], have passed by [today]: whole months between the
/// two, a month not yet whole when [today]'s day of the month is before
/// [start]'s; nothing before [start].
int monthsGone(DateTime start, DateTime today) {
  final months =
      monthIndex(today.year, today.month) -
      monthIndex(start.year, start.month) -
      (today.day < start.day ? 1 : 0);
  return months < 0 ? 0 : months;
}

/// A payment into a loan: its day and the principal it paid back, the
/// amount transferred into the loan.
typedef LoanPayment = ({DateTime day, int amount});

/// What a loan still owes ([owed], today) and on what terms, for
/// [paymentsMade] to work out the principal each period asks.
typedef LoanOwing = ({int owed, int? rate, int months, LoanRepay repay});

/// How many of a loan's payments, the first due on [start] and one each
/// month on its day after, are made by [today] (review 62, 1; review 69,
/// 1; review 70, 1; review 73, 1 and 2), from what the payments booked
/// into it ([paid], in any order; one dated after [today] does not count
/// yet) paid back.
///
/// By amounts, not dates: the principal paid back in all covers the
/// schedule's principal period by period, in order, and the periods it
/// covers are made; what is left over carries to the next. A late, an
/// early, a split or an in-advance payment counts for what it paid. A
/// period counts once at least nine tenths of its principal is paid
/// (rounding, a bank's few dollars). The schedule is that of what is
/// owed now plus what the payments paid back, over the months left at
/// the first payment booked ([terms]).
///
/// The days only say what is overdue: a period whose day has come and
/// that the payments do not cover. Payment days before the first payment
/// booked are counted as made, paid before the book kept them (a loan
/// typed in with its 期初欠款 and 開始日). With no payment booked, no
/// [terms], or a loan paying interest only (no principal a period to
/// count by), the calendar decides: every payment day passed counts.
int paymentsMade(
  DateTime start,
  DateTime today, {
  Iterable<LoanPayment> paid = const [],
  LoanOwing? terms,
}) {
  final day = dayOf(today);
  final first = dayOf(start);
  final before = day.isAfter(first)
      ? monthsGone(first, day) + (day.day == first.day ? 0 : 1)
      : 0;
  final booked = [
    for (final p in paid)
      if (!dayOf(p.day).isAfter(day)) (day: dayOf(p.day), amount: p.amount),
  ]..sort((a, b) => a.day.compareTo(b.day));
  if (booked.isEmpty || terms == null || terms.repay == LoanRepay.interest) {
    return before;
  }
  final earlier = min(monthsGone(first, booked.first.day), terms.months);
  final back = booked.fold(0, (sum, p) => sum + p.amount);
  final schedule = loanSchedule(
    amount: terms.owed + back,
    rate: terms.rate,
    months: terms.months - earlier,
    repay: terms.repay,
  );
  if (schedule == null) return before;
  var covered = 0;
  var asked = 0;
  for (final period in schedule) {
    asked += period.principal;
    if (back + period.principal ~/ 10 < asked) break;
    covered++;
  }
  return earlier + covered;
}

/// The payment days of a loan first paid on [start] that have come by
/// [today] and that the payments booked ([paymentsMade]) do not cover.
int paymentsOverdue(
  DateTime start,
  DateTime today, {
  Iterable<LoanPayment> paid = const [],
  LoanOwing? terms,
}) {
  final calendar = paymentsMade(start, today);
  final made = paymentsMade(start, today, paid: paid, terms: terms);
  return max(0, calendar - made);
}

/// The plan of what is still [owed] on a loan of [months] first paid on
/// [start], at [rate] and paid back by [repay], over the months left by
/// [today] ([paymentsMade], from the days of the payments booked,
/// [paid]; D131, review 53, 2): a payment, early repayment or rate change shows
/// in it, as the bank works it out. Null without a start, or once the
/// term is over.
LoanPlan? currentLoanPlan({
  required int? owed,
  required int? rate,
  required int? months,
  required LoanRepay repay,
  required DateTime? start,
  required DateTime today,
  Iterable<LoanPayment> paid = const [],
}) {
  if (start == null || months == null) return null;
  return loanPlan(
    amount: owed,
    rate: rate,
    months:
        months -
        paymentsMade(
          start,
          today,
          paid: paid,
          terms: _terms(owed, rate, months, repay),
        ),
    repay: repay,
  );
}

/// This month's payment of a loan, split into its interest and its
/// principal (D131): the first period of what is still [owed] over the
/// months left by [today] ([paymentsMade] from the first payment on
/// [start], from the days of the payments booked, [paid]; the whole
/// term before it). Null while a term is missing, or once it is over.
LoanPeriod? currentLoanPeriod({
  required int? owed,
  required int? rate,
  required int? months,
  required LoanRepay repay,
  required DateTime? start,
  required DateTime today,
  Iterable<LoanPayment> paid = const [],
}) {
  if (months == null) return null;
  final left = start == null
      ? months
      : months -
            paymentsMade(
              start,
              today,
              paid: paid,
              terms: _terms(owed, rate, months, repay),
            );
  return loanSchedule(
    amount: owed,
    rate: rate,
    months: left,
    repay: repay,
  )?.first;
}

LoanOwing? _terms(int? owed, int? rate, int months, LoanRepay repay) =>
    owed == null
    ? null
    : (owed: owed, rate: rate, months: months, repay: repay);
