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
/// With [keep] (a term shortened by a prepayment, 縮短年限, D145), the
/// payment ([LoanRepay.even]) or the principal a month
/// ([LoanRepay.principal]) is that, as the bank keeps it, and [months]
/// is the most the schedule runs: it ends with the month that pays the
/// loan off.
///
/// All in whole numbers, so no figure depends on floating point.
List<LoanPeriod>? loanSchedule({
  required int? amount,
  required int? rate,
  required int? months,
  required LoanRepay repay,
  int? keep,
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
      ? keep ?? _levelPayment(amount, yearly, months)
      : 0;
  final share = keep ?? amount ~/ months;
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
    if (keep != null && owed == 0) break;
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

/// What a loan still owes (`owed`, today) and on what terms, for
/// [paymentsMade] to work out the principal each period asks.
typedef LoanOwing = ({int owed, int? rate, int months, LoanRepay repay});

/// The [i]th payment day of a loan first paid on [first], counted from
/// 0: [first]'s day of the month, or the month's last day when it has
/// fewer.
DateTime _due(DateTime first, int i) {
  final month = monthStart(first, i);
  final last = daysInMonth(month.year, month.month);
  return DateTime.utc(month.year, month.month, min(first.day, last));
}

/// The payment days of a loan first paid on [first] that come strictly
/// before [day].
int _duesBefore(DateTime first, DateTime day) {
  if (!day.isAfter(first)) return 0;
  var i = monthsGone(first, day);
  while (_due(first, i + 1).isBefore(day)) {
    i++;
  }
  return _due(first, i).isBefore(day) ? i + 1 : i;
}

/// How many of a loan's payments, the first due on [start] and one each
/// month on its day after, are made by [today] (review 62, 1; review 69,
/// 1; review 70, 1; review 73, 1 and 2; review 76, 1 to 5), from the
/// payments booked into it by then: [paid], each the principal it paid
/// back (its interest booked apart, D131), and [whole], each a payment
/// whose interest is not known (booked before D131, or with none apart).
///
/// The model:
///
/// * Anchor. The payment days before an anchor are taken as made: paid
///   before the book kept them (a loan typed in with its 期初欠款 and
///   開始日), or counted under the terms before they last changed. The
///   anchor is [since], the day the terms last changed, when that is
///   after the first payment booked: the payment days strictly before it
///   count by the calendar, and the payments on or after it by amounts.
///   Otherwise it is the first payment booked, matched to its payment
///   day: the one that leaves the loan [borrowed] (when known) owing what
///   it owes now plus what the payments paid back, else the nearest
///   payment day, a tie read as a late payment.
/// * Amounts. From the anchor on, the schedule is that of what was owed
///   then (what is owed now, [terms], plus what the payments since paid
///   back) over the months left then. The principal paid back covers the
///   schedule's principal period by period, in order, what is left over
///   carrying to the next. A period counts once nine tenths of its
///   principal is paid (rounding, a bank's few dollars). A late, early,
///   split or in-advance payment counts for what it paid.
/// * A payment whose interest is not known ([whole]) pays back the
///   principal of the period it pays, capped at its amount; one beyond
///   that period's payment by more than a tenth is a prepayment, all
///   principal.
/// * Large payments (review 84, 3; review 89, 1 and 4; D149): a payment
///   of more than one and a half of its period (its principal; its
///   payment when booked whole) pays the periods it covers, in order,
///   but none past the payment days come by its day, and at least its
///   own: a catch-up of arrears counts for every period it pays, and one
///   ahead of the calendar for one period. What it pays beyond is principal
///   paid ahead, which lowers what is owed: the schedule from it on is
///   that of what is left over the months left (降低月付金, the bank's
///   usual reading of a payment that came with no answer: an import, a
///   CSV row, a recurring booking), or at [keep] a month for one on or
///   after [prepaidOn], the day the loan's 縮短年限 was answered.
/// * While anything is owed the last period is never made, so a last
///   payment a little short leaves a last period to pay.
/// * With no payment booked, no [terms], or a loan paying interest only
///   (no principal a period to count by), the calendar decides: every
///   payment day passed counts.
///
/// Its limits, as stated: payment days before the anchor are not checked
/// (one missed there stays hidden); a rate the bank changed before
/// [since] was kept counts the payments between by the new rate; a
/// payment made early, before [since], for a payment day after it is not
/// counted.
///
/// This is the fallback of a loan with no count of its own (D144:
/// `LoanProgress.periodsPaid`); one with an anchor never reads it.
int paymentsMade(
  DateTime start,
  DateTime today, {
  Iterable<LoanPayment> paid = const [],
  Iterable<LoanPayment> whole = const [],
  LoanOwing? terms,
  DateTime? since,
  int? borrowed,
  DateTime? prepaidOn,
  int? keep,
}) {
  final day = dayOf(today);
  final first = dayOf(start);
  final before = day.isAfter(first)
      ? monthsGone(first, day) + (day.day == first.day ? 0 : 1)
      : 0;
  final booked = [
    for (final (list, isWhole) in [(paid, false), (whole, true)])
      for (final p in list)
        if (!dayOf(p.day).isAfter(day))
          (day: dayOf(p.day), amount: p.amount, whole: isWhole),
  ]..sort((a, b) => a.day.compareTo(b.day));
  final calendar = before;
  if (booked.isEmpty || terms == null || terms.repay == LoanRepay.interest) {
    return calendar;
  }
  final changed = since == null ? null : dayOf(since);
  final fromChange = changed != null && changed.isAfter(booked.first.day);
  final counted = fromChange
      ? [
          for (final p in booked)
            if (!p.day.isBefore(changed)) p,
        ]
      : booked;
  final back = counted.fold(0, (sum, p) => sum + p.amount);
  final earlier = min(
    fromChange
        ? _duesBefore(first, changed)
        : _firstPeriod(
            first,
            booked.first.day,
            terms,
            terms.owed + back,
            borrowed,
          ),
    terms.months,
  );
  var made = earlier;
  if (counted.isNotEmpty) {
    var owing = terms.owed + back;
    final opening = loanSchedule(
      amount: owing,
      rate: terms.rate,
      months: terms.months - earlier,
      repay: terms.repay,
    );
    if (opening == null) return calendar;
    var schedule = opening;
    var covered = 0;
    // The periods covered before [schedule] was worked out again.
    var base = 0;
    var credit = 0;
    var asked = 0;
    for (final p in counted) {
      final at = covered - base;
      final period = at < schedule.length ? schedule[at] : null;
      if (period != null &&
          (p.whole ? period.payment : period.principal) * 3 < p.amount * 2) {
        // A large payment: the periods come by its day, at least its
        // own; what is beyond, principal paid ahead.
        credit += p.whole ? p.amount - period.interest : p.amount;
        final come = _duesBefore(
          dayOf(start),
          p.day.add(const Duration(days: 1)),
        );
        final limit = max(covered + 1, come - earlier);
        while (covered < limit &&
            covered - base < schedule.length &&
            credit + schedule[covered - base].principal ~/ 10 >=
                asked + schedule[covered - base].principal) {
          asked += schedule[covered - base].principal;
          covered++;
        }
        if (credit > asked && covered - base < schedule.length) {
          final kept =
              keep != null &&
              prepaidOn != null &&
              !p.day.isBefore(dayOf(prepaidOn));
          owing -= credit;
          base = covered;
          credit = 0;
          asked = 0;
          schedule =
              loanSchedule(
                amount: owing,
                rate: terms.rate,
                months: kept
                    ? max(terms.months - earlier - covered, 600)
                    : terms.months - earlier - covered,
                repay: terms.repay,
                keep: kept ? keep : null,
              ) ??
              const [];
        }
        continue;
      }
      credit +=
          p.whole &&
              period != null &&
              p.amount <= period.payment + period.payment ~/ 10
          ? min(p.amount, period.principal)
          : p.amount;
      while (covered - base < schedule.length &&
          credit + schedule[covered - base].principal ~/ 10 >=
              asked + schedule[covered - base].principal) {
        asked += schedule[covered - base].principal;
        covered++;
      }
    }
    made += covered;
  }
  if (terms.owed > 0) made = min(made, terms.months - 1);
  return made;
}

/// The index of the payment day the first payment booked, on [paidOn],
/// paid ([paymentsMade]): the payments before it are those made before the
/// book. Of the payment day passed and the next, the one after which the
/// loan [borrowed] owes [owedThen]; without [borrowed], or when that
/// does not tell them apart, the nearer, a tie read as late.
int _firstPeriod(
  DateTime first,
  DateTime paidOn,
  LoanOwing terms,
  int owedThen,
  int? borrowed,
) {
  if (paidOn.isBefore(first)) return 0;
  var late = monthsGone(first, paidOn);
  while (!_due(first, late + 1).isAfter(paidOn)) {
    late++;
  }
  final early = late + 1;
  final schedule = loanSchedule(
    amount: borrowed,
    rate: terms.rate,
    months: terms.months,
    repay: terms.repay,
  );
  if (schedule != null && early <= schedule.length) {
    int owing(int made) => made == 0 ? borrowed! : schedule[made - 1].balance;
    final offLate = (owing(late) - owedThen).abs();
    final offEarly = (owing(early) - owedThen).abs();
    if (offLate != offEarly) return offEarly < offLate ? early : late;
  }
  final sinceLate = paidOn.difference(_due(first, late));
  final untilEarly = _due(first, early).difference(paidOn);
  return untilEarly < sinceLate ? early : late;
}
