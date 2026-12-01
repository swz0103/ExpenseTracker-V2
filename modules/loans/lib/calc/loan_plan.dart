import 'dart:math' show max, min;

import 'package:core/time/month_arithmetic.dart' show daysInMonth, monthIndex;
import 'package:core/time/utc_days.dart' show dayOf, monthStart;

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

/// How many days after the first transfer of a loan payment another
/// transfer still belongs to the same payment (review 70, 1): one
/// month's payment split in two transfers, or the rest paid within a
/// bank's 寬限期, counts as one period, not two. Payments carry no share
/// of the period's amount here, so the rule is by date alone.
const loanPaymentGraceDays = 7;

/// How many of a loan's payments, the first due on [start] and one each
/// month on its day after, are behind by [today] (review 62, 1; review
/// 69, 1; review 70, 1), from the days of the payments into the loan
/// booked ([paid], in any order; one dated after [today] does not count
/// yet). Payments are matched to periods in date order:
/// - transfers within [loanPaymentGraceDays] of a payment's first are
///   that payment, split;
/// - a payment is the period whose payment day is nearest to it (late
///   for the one before, or early for the next one; a tie is late), or
///   the next period still open when that one is already paid and the
///   payment comes after its day (an extra payment between two days is
///   the next period's, paid early); one on or before the day of a
///   period already paid is an extra repayment and counts no period;
/// - a period with no payment before one that has is past: the
///   schedule moves on with the calendar.
/// The count is never below the payment days passed less the latest
/// (the calendar moves on for months left unpaid), never more than one
/// ahead of them, and with no payment booked at all every payment day
/// passed counts as made. What is owed already counts every payment
/// booked, so the months left are counted the same way, and an overdue
/// payment is drafted as its own month's.
int paymentsMade(
  DateTime start,
  DateTime today, {
  Iterable<DateTime> paid = const [],
}) {
  final day = dayOf(today);
  final first = dayOf(start);
  final before = day.isAfter(first)
      ? monthsGone(first, day) + (day.day == first.day ? 0 : 1)
      : 0;
  final booked = [
    for (final d in paid)
      if (!dayOf(d).isAfter(day)) dayOf(d),
  ]..sort();
  // A book that keeps none of the loan's payments (its 期初欠款 and
  // 開始日 typed in) follows the calendar.
  if (booked.isEmpty) return before;
  var made = 0;
  DateTime? payment;
  for (final d in booked) {
    if (payment != null &&
        d.difference(payment).inDays <= loanPaymentGraceDays) {
      continue;
    }
    final period = _nearestDue(first, d);
    if (period >= made) {
      made = period + 1;
    } else if (d.isAfter(_dueDay(first, made - 1))) {
      made++;
    } else {
      continue;
    }
    payment = d;
  }
  return max(before - 1, min(made, before + 1));
}

/// The index of the payment day of a loan first paid on [first] nearest
/// to [day]: the earlier one on a tie, the first before it.
int _nearestDue(DateTime first, DateTime day) {
  if (!day.isAfter(first)) return 0;
  var index = monthsGone(first, day);
  // [monthsGone] reads a month's clamped last day as not yet whole.
  while (!_dueDay(first, index + 1).isAfter(day)) {
    index++;
  }
  final late = day.difference(_dueDay(first, index)).inDays;
  final early = _dueDay(first, index + 1).difference(day).inDays;
  return early < late ? index + 1 : index;
}

/// The [index]th payment day of a loan first paid on [first]: its day of
/// the month, or the month's last day when the month is shorter.
DateTime _dueDay(DateTime first, int index) {
  final month = monthStart(first, index);
  final last = daysInMonth(month.year, month.month);
  return DateTime.utc(
    month.year,
    month.month,
    first.day > last ? last : first.day,
  );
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
  Iterable<DateTime> paid = const [],
}) {
  if (start == null || months == null) return null;
  return loanPlan(
    amount: owed,
    rate: rate,
    months: months - paymentsMade(start, today, paid: paid),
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
  Iterable<DateTime> paid = const [],
}) {
  if (months == null) return null;
  final left = start == null
      ? months
      : months - paymentsMade(start, today, paid: paid);
  return loanSchedule(
    amount: owed,
    rate: rate,
    months: left,
    repay: repay,
  )?.first;
}
