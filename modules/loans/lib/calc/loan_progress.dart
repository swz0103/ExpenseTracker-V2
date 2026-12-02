import 'dart:math' show max, min;

import 'package:core/time/utc_days.dart' show dayOf;

import 'loan_plan.dart';

/// What a prepayment does to what is left (D145): the same payment over
/// fewer months ([shorten], 縮短年限), or the same months at a lower
/// payment ([lower], 降低月付金).
enum LoanPrepay { shorten, lower }

/// The periods of a loan paid as the person counted them (D144, 目前已繳
/// 幾期): `periods` paid on `asOf`.
typedef LoanAnchor = ({int periods, DateTime asOf});

/// A repayment that says which period it pays (D144): its day, and the
/// period, counted from 1.
typedef LoanMark = ({DateTime day, int period});

/// What the last prepayment chose (D145): from `on`, `kind`; for
/// [LoanPrepay.shorten] the payment ([LoanRepay.even]) or the principal
/// a month ([LoanRepay.principal]) the bank keeps, `keep`.
typedef LoanPrepayChoice = ({LoanPrepay kind, DateTime on, int? keep});

/// Where a loan stands today: how many of its periods are paid, what is
/// still due and what each month asks from here. Every figure of a loan
/// (每月約, the 記一筆還款 draft, the account form's preview, 尚欠-based
/// plans) is read from one of these, so they all count the same.
final class LoanProgress {
  const LoanProgress({
    required this.owed,
    required this.rate,
    required this.months,
    required this.repay,
    required this.start,
    required this.today,
    this.anchor,
    this.marks = const [],
    this.paid = const [],
    this.whole = const [],
    this.since,
    this.borrowed,
    this.prepay,
  });

  /// What the book says is still owed today.
  final int? owed;

  /// The yearly rate in hundredths of a percent; null is no interest.
  final int? rate;

  /// The months the loan runs, as its terms keep them now.
  final int? months;
  final LoanRepay repay;

  /// The day of the first payment, from which payment days are counted.
  final DateTime? start;
  final DateTime today;

  /// The count the person gave, if any (D144).
  final LoanAnchor? anchor;

  /// The repayments that say which period they pay (D144).
  final List<LoanMark> marks;

  /// The payments booked, for the fallback count ([paymentsMade]) and
  /// for what the payments booked whole hid ([owedTruly]).
  final List<LoanPayment> paid;
  final List<LoanPayment> whole;
  final DateTime? since;
  final int? borrowed;

  /// What the last prepayment chose (D145); null when none did.
  final LoanPrepayChoice? prepay;

  /// How many periods are paid by [today] (D144). The design:
  ///
  /// * With an [anchor], the count is the person's: the periods they said
  ///   were paid on its day, or the highest period a repayment on or after
  ///   that day says it paid, whichever is more. Nothing is guessed from
  ///   days or amounts, so a late, early, split, whole or prepaid payment,
  ///   a rate change or a book opened mid-loan counts as it was said.
  /// * Without one (a book before D144), the count is still inferred from
  ///   the payment days and amounts ([paymentsMade]), with any period a
  ///   repayment says it paid as a floor; the loan's page asks for the
  ///   count (填入目前已繳期數，計算會更準).
  ///
  /// Never more than [months].
  int get periodsPaid {
    final day = dayOf(today);
    final from = anchor == null ? null : dayOf(anchor!.asOf);
    var said = 0;
    for (final m in marks) {
      final on = dayOf(m.day);
      if (on.isAfter(day) || (from != null && on.isBefore(from))) continue;
      said = max(said, m.period);
    }
    final count = max(anchor?.periods ?? _inferred, said);
    return months == null ? count : min(count, months!);
  }

  int get _inferred {
    final first = start;
    final term = months;
    if (first == null || term == null) return 0;
    return paymentsMade(
      first,
      today,
      paid: paid,
      whole: whole,
      terms: owed == null
          ? null
          : (owed: owed!, rate: rate, months: term, repay: repay),
      since: since,
      borrowed: borrowed,
    );
  }

  /// The period a repayment made now pays: the first not yet paid.
  int get nextPeriod => periodsPaid + 1;

  /// The payment days come by [today] that [periodsPaid] does not cover.
  int get overdue {
    final first = start;
    if (first == null) return 0;
    return max(0, paymentsMade(first, today) - periodsPaid);
  }

  /// What is owed as the bank has it (review 78, 3): [owed], plus the
  /// interest that payments booked whole (before D131) took off it as if
  /// it were principal, estimated month by month from what was owed
  /// before each.
  int? get owedTruly {
    final now = owed;
    if (now == null || whole.isEmpty || repay == LoanRepay.interest) {
      return now;
    }
    final booked = [
      for (final p in paid) (day: p.day, amount: p.amount, whole: false),
      for (final p in whole) (day: p.day, amount: p.amount, whole: true),
    ]..sort((a, b) => a.day.compareTo(b.day));
    var balance = now;
    for (final p in booked) {
      balance += p.amount;
    }
    final yearly = BigInt.from(rate ?? 0);
    for (final p in booked) {
      final interest = p.whole
          ? min(
              p.amount,
              roundedQuotient(
                BigInt.from(max(0, balance)) * yearly,
                BigInt.from(120000),
                loanInterestRounding,
              ).toInt(),
            )
          : 0;
      balance -= p.amount - interest;
    }
    return balance;
  }

  /// Whether there is a count to plan from: a first payment day, or the
  /// person's own count.
  bool get counted => start != null || anchor != null;

  /// The months from here: what is still owed ([owedTruly]) over the
  /// months not yet paid; with a
  /// shortened term (D145) at the payment the bank keeps. Null while a
  /// term is missing, or once it is over.
  List<LoanPeriod>? get schedule {
    final term = months;
    if (term == null) return null;
    final amount = owedTruly;
    final choice = prepay;
    return loanSchedule(
      amount: amount,
      rate: rate,
      months: term - periodsPaid,
      repay: repay,
      keep: choice?.kind == LoanPrepay.shorten ? choice?.keep : null,
    );
  }

  /// The plan from here ([schedule]); null without a count to plan from
  /// ([counted]), or while a term is missing.
  LoanPlan? get plan {
    final periods = counted ? schedule : null;
    if (periods == null) return null;
    var interest = 0;
    for (final p in periods) {
      interest += p.interest;
    }
    return (
      first: periods.first.payment,
      last: periods.last.payment,
      interest: interest,
    );
  }

  /// This month's payment, split into interest and principal (D131); the
  /// first month of the loan before any count.
  LoanPeriod? get thisPeriod => schedule?.first;

  /// The principal beyond what [period] and the periods before it not yet
  /// paid ask, when a repayment of [principal] pays more than that by over
  /// a tenth (a prepayment, D145); null otherwise, or for a loan paying
  /// interest only.
  int? prepaidBy(int principal, int period) {
    final periods = schedule;
    if (periods == null || repay == LoanRepay.interest) return null;
    final paidBefore = periodsPaid;
    var asked = 0;
    for (var k = paidBefore; k < max(period, paidBefore + 1); k++) {
      if (k - paidBefore >= periods.length) break;
      asked += periods[k - paidBefore].principal;
    }
    final extra = principal - asked;
    return extra > asked ~/ 10 && extra > 0 ? extra : null;
  }

  /// The loan's months and the choice to keep once a repayment of
  /// [principal] for [period], on [day], is prepaid as [kind] (D145):
  /// shortened, the payment of now kept and the months cut to when what
  /// is left is paid off; lowered, the months as they are.
  ({int months, LoanPrepayChoice choice})? afterPrepay(
    LoanPrepay kind, {
    required int principal,
    required int period,
    required DateTime day,
  }) {
    final term = months;
    final now = thisPeriod;
    final amount = owedTruly;
    if (term == null || now == null || amount == null) return null;
    if (kind == LoanPrepay.lower) {
      return (months: term, choice: (kind: kind, on: day, keep: null));
    }
    final keep = repay == LoanRepay.principal ? now.principal : now.payment;
    final rest = loanSchedule(
      amount: amount - principal,
      rate: rate,
      months: max(1, term - period),
      repay: repay,
      keep: keep,
    );
    return (
      months: period + (rest?.length ?? 0),
      choice: (kind: kind, on: day, keep: keep),
    );
  }
}
