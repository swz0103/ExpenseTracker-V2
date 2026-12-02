import 'dart:math' show max, min;

import 'package:core/time/utc_days.dart' show dayOf;

import 'loan_count.dart';
import 'loan_plan.dart';

export 'loan_count.dart' show LoanRepayment;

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

/// A repayment that says no period (review 82, 1): its day, what it
/// paid back, and whether it was booked whole, its interest inside
/// (review 84, 6: a plain 轉帳, an import, a CSV row).
typedef LoanUnmarked = ({DateTime day, int amount, bool whole});

/// What the last prepayment chose (D145): from `on`, `kind`; for
/// [LoanPrepay.shorten] the payment ([LoanRepay.even]) or the principal
/// a month ([LoanRepay.principal]) the bank keeps, `keep`, always more
/// than nothing. The months are never cut with it (review 82, 3): the
/// term ends when the balance at `keep` a month does, so deleting,
/// reducing or undoing the prepayment's entry changes the end with it.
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
    this.unmarked = const [],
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

  /// The repayments that say no period (review 82, 1): a plain 轉帳 into
  /// the loan, an import, a CSV row or one booked by an older app.
  final List<LoanUnmarked> unmarked;

  /// The payments booked, for the fallback count ([paymentsMade]) and
  /// for what the payments booked whole hid ([owedTruly]).
  final List<LoanPayment> paid;
  final List<LoanPayment> whole;
  final DateTime? since;
  final int? borrowed;

  /// What the last prepayment chose (D145); null when none did.
  final LoanPrepayChoice? prepay;

  /// How many periods are paid by [today]: the payment days the person
  /// has settled (D151, [settledPeriods]). With an [anchor], from the
  /// periods the person gave as its day began (D144); without one, from
  /// where [paymentsMade] starts. A period said is the count from its
  /// repayment on; one booked with none settles the periods due by its
  /// day or within half a month of it; what is left after is principal
  /// paid ahead, which settles no period.
  ///
  /// Never more than [months], but for a shortened term, which the
  /// balance ends ([shortened]).
  int get periodsPaid {
    final day = dayOf(today);
    final tagged = _tagged;
    var said = 0;
    for (final m in marks) {
      final on = dayOf(m.day);
      if (on.isAfter(day)) continue;
      if (anchor != null && on.isBefore(dayOf(anchor!.asOf))) continue;
      said = max(said, m.period);
    }
    final from = anchor == null ? null : dayOf(anchor!.asOf);
    if (from == null) return _capped(max(_inferred(tagged), said));
    if (repay == LoanRepay.interest) {
      return _capped(max(anchor!.periods, said));
    }
    final repayments = [
      for (final r in tagged)
        if (!r.day.isBefore(from) && !r.day.isAfter(day)) r,
    ];
    final count = settledPeriods(
      count: anchor!.periods,
      owing: (owedTruly ?? 0) + repayments.fold(0, (sum, r) => sum + r.amount),
      repayments: repayments,
      due: _dueBy,
      rate: rate,
      months: months ?? 0,
      repay: repay,
      keepFrom: prepay?.on,
      keep: shortened ? prepay!.keep : null,
      paidOff: (owed ?? 1) <= 0,
    );
    return _capped(max(count, said));
  }

  int _capped(int count) =>
      months == null || shortened ? count : min(count, months!);

  /// The periods due by [day], [day] among them: the payment days come by
  /// it from [start]; with an [anchor], never fewer than the person's
  /// count and the payment days after its day (on [start]'s days of the
  /// month, or a month on from its day without one): the person's count
  /// takes in the periods due by its day.
  int _dueBy(DateTime day) {
    final first = start;
    final calendar = first == null ? 0 : dueDaysBy(first, day);
    final count = anchor;
    if (count == null) return calendar;
    final asOf = dayOf(count.asOf);
    final since = first == null
        ? dueDaysBy(asOf, day) - 1
        : dueDaysBy(first, day) - dueDaysBy(first, asOf);
    return max(calendar, count.periods + max(0, since));
  }

  /// Every repayment booked by [today], in the order of its day, with the
  /// period it says ([marks]): one of [unmarked] says none, and the marks
  /// of a day go to that day's others in turn.
  List<LoanRepayment> get _tagged {
    final day = dayOf(today);
    final plain = <(DateTime, int, bool), int>{};
    for (final u in unmarked) {
      final key = (dayOf(u.day), u.amount, u.whole);
      plain[key] = (plain[key] ?? 0) + 1;
    }
    final said = <DateTime, List<int>>{};
    for (final m in marks) {
      (said[dayOf(m.day)] ??= []).add(m.period);
    }
    for (final periods in said.values) {
      periods.sort();
    }
    final tagged = <LoanRepayment>[];
    for (final (list, isWhole) in [(paid, false), (whole, true)]) {
      for (final p in list) {
        final on = dayOf(p.day);
        if (on.isAfter(day)) continue;
        final key = (on, p.amount, isWhole);
        int? period;
        if ((plain[key] ?? 0) > 0) {
          plain[key] = plain[key]! - 1;
        } else if (said[on] case final periods? when periods.isNotEmpty) {
          period = periods.removeAt(0);
        }
        tagged.add((day: on, amount: p.amount, whole: isWhole, period: period));
      }
    }
    // Stable: a day's repayments keep the book's order.
    return _byDay(tagged);
  }

  /// Whether a repayment of [principal], its interest apart, pays a
  /// period by itself (review 84, 5): half a period's principal or more,
  /// as the count reads one that says none. Any does on a loan paying
  /// interest only, and on one with nothing left to pay.
  bool paysAPeriod(int principal) {
    if (repay == LoanRepay.interest) return true;
    final asked = thisPeriod?.principal ?? 0;
    return principal * 2 >= asked;
  }

  /// The periods from [nextPeriod] on a repayment of [principal], its
  /// interest apart, pays in full (review 84, 4), each with a tenth's
  /// slack as [prepaidBy] allows; at least one.
  int periodsCoveredBy(int principal) {
    final periods = schedule;
    if (periods == null || repay == LoanRepay.interest) return 1;
    var asked = 0;
    var n = 0;
    for (final p in periods) {
      if (asked + p.principal > principal + p.principal ~/ 10) break;
      asked += p.principal;
      n++;
    }
    return max(1, n);
  }

  int _inferred(List<LoanRepayment> tagged) {
    final first = start;
    final term = months;
    if (first == null || term == null) return 0;
    return paymentsMade(
      first,
      today,
      paid: [
        for (final r in tagged)
          if (!r.whole) (day: r.day, amount: r.amount),
      ],
      whole: [
        for (final r in tagged)
          if (r.whole) (day: r.day, amount: r.amount),
      ],
      paidPeriods: [
        for (final r in tagged)
          if (!r.whole) r.period,
      ],
      wholePeriods: [
        for (final r in tagged)
          if (r.whole) r.period,
      ],
      terms: owed == null
          ? null
          : (owed: owed!, rate: rate, months: term, repay: repay),
      since: since,
      borrowed: borrowed,
      prepaidOn: prepay?.on,
      keep: shortened ? prepay!.keep : null,
    );
  }

  /// The period a repayment made now pays: the first not yet paid.
  int get nextPeriod => periodsPaid + 1;

  /// The payment days come before [today] that [periodsPaid] does not
  /// cover; never below nothing.
  int get overdue {
    final yesterday = dayOf(today).subtract(const Duration(days: 1));
    if (start == null && anchor == null) return 0;
    return max(0, _dueBy(yesterday) - periodsPaid);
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

  /// Whether the last prepayment shortened the term (縮短年限, D145): the
  /// loan then ends when what is owed at the payment kept does, whatever
  /// [months] say, so months an earlier version cut for it are passed
  /// over (review 82, 3).
  bool get shortened =>
      prepay?.kind == LoanPrepay.shorten && (prepay?.keep ?? 0) > 0;

  /// The months the loan runs as it stands: [months], or for a shortened
  /// term the periods paid and those [schedule] has left (剩餘期數). The
  /// months to keep when a shortened term's choice is let go (review 84,
  /// 1: a terms edit, a later 降低月付金), so the shortening holds as the
  /// loan's own months.
  int? get term => shortened && months != null
      ? periodsPaid + (schedule?.length ?? 0)
      : months;

  /// The months from here: what is still owed ([owedTruly]) over the
  /// months not yet paid; with a shortened term ([shortened], D145) at
  /// the payment the bank keeps, until it is paid off. Null while a term
  /// is missing, or once it is over.
  List<LoanPeriod>? get schedule => _scheduleAfter(periodsPaid);

  List<LoanPeriod>? _scheduleAfter(int paid, [int plus = 0]) {
    final term = months;
    final owing = owedTruly;
    if (term == null) return null;
    final short = shortened;
    return loanSchedule(
      amount: owing == null ? null : owing + plus,
      rate: rate,
      months: short ? max(term - paid, _longest) : term - paid,
      repay: repay,
      keep: short ? prepay!.keep : null,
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

  /// The choice to keep once a repayment on [day] is prepaid as [kind]
  /// (D145): shortened, the payment of now kept, which ends the loan
  /// sooner; lowered, what is owed spread over the months left. The
  /// months are never changed (review 82, 3). Null without a payment of
  /// now to keep.
  LoanPrepayChoice? prepayChoice(LoanPrepay kind, DateTime day) {
    final now = thisPeriod;
    if (months == null || now == null) return null;
    if (kind == LoanPrepay.lower) return (kind: kind, on: day, keep: null);
    final keep = repay == LoanRepay.principal ? now.principal : now.payment;
    if (keep <= 0) return null;
    return (kind: kind, on: day, keep: keep);
  }
}

/// The most months a shortened term runs: one whose payment kept no
/// longer pays its interest would never end.
const _longest = 600;

/// [repayments] by day, those of one day in the order given.
List<LoanRepayment> _byDay(List<LoanRepayment> repayments) {
  final indexed = [...repayments.indexed]
    ..sort((a, b) {
      final byDay = a.$2.day.compareTo(b.$2.day);
      return byDay != 0 ? byDay : a.$1 - b.$1;
    });
  return [for (final (_, r) in indexed) r];
}
