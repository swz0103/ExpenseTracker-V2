import 'dart:math' show max, min;

import 'package:core/money/rounded_divide.dart';
import 'package:core/time/month_arithmetic.dart' show daysInMonth, monthIndex;
import 'package:core/time/utc_days.dart' show dayOf, monthStart;
import 'package:ledger_accounts/model/loan_terms.dart'
    show LoanPayment, LoanRepay;

import 'loan_count.dart';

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
  LoanRounding.halfUp => roundedDivide(numerator, denominator),
};

/// A year's rate in hundredths of a percent, over twelve months, as the
/// divisor of `amount x rate`: 100 x 100 x 12. A month's interest is
/// `owed x rate / monthlyRateDivisor` wherever it is worked out.
final monthlyRateDivisor = BigInt.from(120000);

/// The most months a shortened term runs (縮短年限): one whose payment
/// kept no longer pays its interest would never end, so the payment kept
/// is spread over at least this many when the term is worked out again.
const longestKeptTerm = 600;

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
///
/// The payment or principal a month is at least NT\$1: a few NT\$ over
/// many months ends early, the schedule with the month that pays it off,
/// rather than asking nothing month after month.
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
    monthlyRateDivisor,
    loanInterestRounding,
  ).toInt();

  final level = repay == LoanRepay.even
      ? keep ?? _levelPayment(amount, yearly, months)
      : 0;
  final share = keep ?? _evenShare(amount, months);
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
    // Paid off: no month after asks nothing.
    if (owed == 0) break;
  }
  return periods;
}

/// The first month of [loanSchedule] on the same terms, worked out alone:
/// the count asks it of every period it settles ([settledPeriods]).
LoanPeriod? loanFirstPeriod({
  required int? amount,
  required int? rate,
  required int? months,
  required LoanRepay repay,
  int? keep,
}) {
  if (amount == null || months == null || amount < 1 || months < 1) {
    return null;
  }
  if (rate != null && rate < 0) return null;
  final yearly = BigInt.from(rate ?? 0);
  final interest = roundedQuotient(
    BigInt.from(amount) * yearly,
    monthlyRateDivisor,
    loanInterestRounding,
  ).toInt();
  final wanted = switch (repay) {
    LoanRepay.interest => 0,
    LoanRepay.principal => keep ?? _evenShare(amount, months),
    LoanRepay.even =>
      (keep ?? _levelPayment(amount, yearly, months)) - interest,
  };
  final principal = months == 1 ? amount : wanted.clamp(0, amount);
  return (
    payment: principal + interest,
    interest: interest,
    principal: principal,
    balance: amount - principal,
  );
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

/// The principal a month of [amount] paid back evenly over [months]
/// (本金平均): what the division gives, at least NT$1, so a few NT$ over
/// many months is paid off early rather than asking nothing month after
/// month.
int _evenShare(int amount, int months) => max(1, amount ~/ months);

/// The level payment of an equal-payment loan, rounded once:
/// `P r / (1 - (1 + r)^-n)` with `r = yearly / 120000`, which in whole
/// numbers is `P yearly q^n / (120000 (q^n - 120000^n))` for
/// `q = 120000 + yearly`. At no interest it is the even share. At least
/// NT\$1, so a few NT\$ over many months is paid off early rather than
/// asking nothing month after month.
int _levelPayment(int amount, BigInt yearly, int months) {
  final principal = BigInt.from(amount);
  if (yearly == BigInt.zero) {
    return max(
      1,
      roundedQuotient(
        principal,
        BigInt.from(months),
        loanInterestRounding,
      ).toInt(),
    );
  }
  final grown = (monthlyRateDivisor + yearly).pow(months);
  return max(
    1,
    roundedQuotient(
      principal * yearly * grown,
      monthlyRateDivisor * (grown - monthlyRateDivisor.pow(months)),
      loanInterestRounding,
    ).toInt(),
  );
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

/// The payment days of a loan first paid on [first] that come by [day],
/// [day] among them.
int dueDaysBy(DateTime first, DateTime day) =>
    _duesBefore(dayOf(first), dayOf(day).add(const Duration(days: 1)));

/// The [n]th payment day, counted from 1, of a loan first paid on [first].
DateTime paymentDay(DateTime first, int n) => _due(dayOf(first), n - 1);

/// How many of a loan's payments, the first due on [start] and one each
/// month on its day after, are made by [today], for a loan with no count
/// of its own (D144), from the repayments booked into it by then: [paid],
/// each the principal it paid back (its interest booked apart, D131), and
/// [whole], each a payment whose interest is not known (booked before
/// D131, or with none apart); [paidPeriods] and [wholePeriods], beside
/// them, the period each says it paid, if any.
///
/// Where the count starts: the payment days before it are taken as made,
/// paid before the book kept them (a loan typed in with its 期初欠款 and
/// 開始日), or counted under the terms before they last changed. It is
/// [since], the day the terms last changed, when that is after the first
/// repayment booked: the payment days strictly before it count by the
/// calendar. Otherwise it is the first repayment booked, matched to its
/// payment day: the one that leaves the loan [borrowed] (when known)
/// owing what it owes now plus what the repayments paid back, else the
/// nearest payment day, a tie read as a late payment. From there the
/// repayments settle the periods by D151 ([settledPeriods]), what was
/// owed then being what is owed now, [terms], plus what they paid back;
/// [keep] is the payment kept from [prepaidOn], the day 縮短年限 was
/// answered. While anything is owed the last period is never made.
///
/// With no repayment booked, no [terms], or a loan paying interest only
/// (no principal a period to count by), the calendar decides: every
/// payment day passed counts.
///
/// What was paid ahead before [since] and held for a payment day after it
/// is carried in on that day and measured again on the terms of now
/// (review 99, 4).
///
/// Its limits, as stated: payment days before where the count starts are
/// not checked (one missed there stays hidden); a rate the bank changed
/// before [since] was kept counts the repayments between by the new rate,
/// and what was held before it is measured on the terms of now.
int paymentsMade(
  DateTime start,
  DateTime today, {
  Iterable<LoanPayment> paid = const [],
  Iterable<LoanPayment> whole = const [],
  List<int?>? paidPeriods,
  List<int?>? wholePeriods,
  LoanOwing? terms,
  DateTime? since,
  int? borrowed,
  DateTime? prepaidOn,
  int? keep,
}) => loanCount(
  start,
  today,
  paid: paid,
  whole: whole,
  paidPeriods: paidPeriods,
  wholePeriods: wholePeriods,
  terms: terms,
  since: since,
  borrowed: borrowed,
  prepaidOn: prepaidOn,
  keep: keep,
).settled;

/// [paymentsMade], with the periods paid ahead and held (D151); [paidOff]
/// as the bank has it when known (review 103, 2), else by [terms]' owed.
LoanCount loanCount(
  DateTime start,
  DateTime today, {
  Iterable<LoanPayment> paid = const [],
  Iterable<LoanPayment> whole = const [],
  List<int?>? paidPeriods,
  List<int?>? wholePeriods,
  LoanOwing? terms,
  DateTime? since,
  int? borrowed,
  DateTime? prepaidOn,
  int? keep,
  bool? paidOff,
}) {
  final day = dayOf(today);
  final first = dayOf(start);
  final before = day.isAfter(first)
      ? monthsGone(first, day) + (day.day == first.day ? 0 : 1)
      : 0;
  final booked = [
    for (final (list, periods, isWhole) in [
      (paid, paidPeriods, false),
      (whole, wholePeriods, true),
    ])
      for (final (i, p) in list.indexed)
        if (!dayOf(p.day).isAfter(day))
          (
            day: dayOf(p.day),
            amount: p.amount,
            whole: isWhole,
            period: periods == null || i >= periods.length ? null : periods[i],
          ),
  ]..sort((a, b) => a.day.compareTo(b.day));
  final calendar = before;
  if (booked.isEmpty || terms == null || terms.repay == LoanRepay.interest) {
    return (settled: calendar, ahead: 0, held: 0, prepaid: 0);
  }
  final changed = since == null ? null : dayOf(since);
  final fromChange = changed != null && changed.isAfter(booked.first.day);
  final counted = fromChange
      ? [
          for (final p in booked)
            if (!p.day.isBefore(changed)) p,
        ]
      : [...booked];
  // What was paid ahead before the change and held for a payment day
  // after it (review 99, 4): carried in, to be measured again on the terms
  // of now, from the change day.
  final carried = fromChange
      ? settledPeriods(
          count: _firstPeriod(
            first,
            booked.first.day,
            terms,
            terms.owed + booked.fold(0, (sum, p) => sum + p.amount),
            borrowed,
          ),
          owing: terms.owed + booked.fold(0, (sum, p) => sum + p.amount),
          repayments: [
            for (final p in booked)
              if (p.day.isBefore(changed)) p,
          ],
          due: (on) => dueDaysBy(first, on),
          rate: terms.rate,
          months: terms.months,
          repay: terms.repay,
          today: changed.subtract(const Duration(days: 1)),
          keepFrom: prepaidOn,
          keep: keep,
        ).held
      : 0;
  if (carried > 0) {
    counted.insert(0, (
      day: changed!,
      amount: carried,
      whole: false,
      period: null,
    ));
  }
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
  final off = paidOff ?? terms.owed <= 0;
  final reckoned = settledPeriods(
    count: earlier,
    owing: terms.owed + back,
    repayments: counted,
    due: (on) => dueDaysBy(first, on),
    rate: terms.rate,
    months: terms.months,
    repay: terms.repay,
    today: day,
    keepFrom: prepaidOn,
    keep: keep,
    paidOff: off,
  );
  return (
    settled: !off ? min(reckoned.settled, terms.months - 1) : reckoned.settled,
    ahead: reckoned.ahead,
    held: reckoned.held,
    prepaid: reckoned.prepaid,
  );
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
