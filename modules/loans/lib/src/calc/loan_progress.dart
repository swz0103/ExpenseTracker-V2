import 'dart:math' show max, min;

import 'package:core/time/month_arithmetic.dart' show daysInMonth;
import 'package:core/time/utc_days.dart' show dayOf, monthStart;

import 'package:ledger_accounts/model/loan_terms.dart';

import 'loan_count.dart';
import 'loan_plan.dart';

export 'loan_count.dart' show LoanRepayment;

/// Where a loan stands today: how many of its periods are paid, what is
/// still due and what each month asks from here. Every figure of a loan
/// (每月約, the 記一筆還款 draft, the account form's preview, 尚欠-based
/// plans) is read from one of these, so they all count the same.
final class LoanProgress extends LoanStanding {
  const LoanProgress({
    required super.owed,
    required super.rate,
    required super.months,
    required super.repay,
    required super.start,
    required super.today,
    super.anchor,
    super.marks = const [],
    super.unmarked = const [],
    super.paid = const [],
    super.whole = const [],
    super.since,
    super.borrowed,
    super.prepay,
    super.dueDay,
  });

  /// Where a loan stands from what [s] says of it.
  LoanProgress.of(LoanStanding s)
    : this(
        owed: s.owed,
        rate: s.rate,
        months: s.months,
        repay: s.repay,
        start: s.start,
        today: s.today,
        anchor: s.anchor,
        marks: s.marks,
        unmarked: s.unmarked,
        paid: s.paid,
        whole: s.whole,
        since: s.since,
        borrowed: s.borrowed,
        prepay: s.prepay,
        dueDay: s.dueDay,
      );

  /// What the count starts from, worked out once ([_basisNow]).
  _Basis get _basis => _bases[this] ??= _basisNow;

  /// The first payment day the payment days are counted from.
  DateTime? get _first => _basis.first;

  /// The count to go on from: the person's own ([anchor]), or, for a loan
  /// partly paid back before the book, the one reckoned; null when the
  /// count starts with the loan's first repayment.
  LoanAnchor? get _from => _basis.from;

  /// Whether [_from] is reckoned, not said.
  bool get _reckoned => _basis.reckoned;

  /// With no 開始日 kept, [start] is only the first repayment booked. A loan
  /// that owed less than it [borrowed] by then was paid for some time
  /// before the book kept it, and that repayment is not its first period
  /// (A56, G10: 400,000 over 60 months owing 286,000 asked 5,122 a month in
  /// place of 7,099 from its first repayment on). The periods before are
  /// those whose schedule leaves no less than what it owed; or, when that
  /// repayment says its period, the ones before it. The payment day it
  /// paid is the nearest on [dueDay].
  _Basis get _basisNow {
    final paidFirst = start;
    if (anchor != null || paidFirst == null) {
      return (first: paidFirst, from: anchor, reckoned: false);
    }
    final day = dayOf(paidFirst);
    final booked = [
      for (final r in paid) r.day,
      for (final r in whole) r.day,
      for (final r in unmarked) r.day,
      for (final r in marks) r.day,
    ];
    if (booked.isEmpty || booked.any((d) => dayOf(d).isBefore(day))) {
      return (first: paidFirst, from: null, reckoned: false);
    }
    if (!booked.any((d) => dayOf(d) == day)) {
      return (first: paidFirst, from: null, reckoned: false);
    }
    final before = _paidBefore(day);
    if (before == null) {
      return (first: paidFirst, from: null, reckoned: false);
    }
    final due = _nearestDue(day);
    return (
      first: due,
      from: (periods: before, asOf: due.subtract(const Duration(days: 1))),
      reckoned: true,
    );
  }

  /// The periods paid before the first repayment booked, on [day]; null
  /// when it owed all it borrowed then, or that is not known.
  int? _paidBefore(DateTime day) {
    final amount = borrowed;
    final term = months;
    if (amount == null || term == null || repay == LoanRepay.interest) {
      return null;
    }
    final then = _owedBefore(day);
    if (then <= 0 || then >= amount) return null;
    for (final m in marks) {
      if (dayOf(m.day) == day && m.period > 1) return m.period - 1;
    }
    final schedule = loanSchedule(
      amount: amount,
      rate: rate,
      months: term,
      repay: repay,
    );
    if (schedule == null) return null;
    // A few dollars of rounding, or of a bank's own, are no period.
    final made = schedule
        .takeWhile((p) => p.balance + p.principal ~/ 20 >= then)
        .length;
    return made == 0 ? null : min(made, term - 1);
  }

  /// The payment day nearest [day], a tie read as paid late; [day] itself
  /// when the loan keeps no [dueDay].
  DateTime _nearestDue(DateTime day) {
    final on = dueDay;
    if (on == null) return day;
    DateTime due(int month) {
      final at = monthStart(day, month);
      return DateTime.utc(
        at.year,
        at.month,
        min(on, daysInMonth(at.year, at.month)),
      );
    }

    return [due(-1), due(0), due(1)].reduce(
      (a, b) => b.difference(day).abs() < a.difference(day).abs() ? b : a,
    );
  }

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
    // Paid off: every period is paid (review 99, 2); a shortened term's
    // are those settled and those paid ahead.
    var said = 0;
    for (final m in marks) {
      final on = dayOf(m.day);
      if (on.isAfter(day)) continue;
      if (_from case final from? when on.isBefore(dayOf(from.asOf))) continue;
      said = max(said, m.period);
    }
    final count = _capped(max(_count.settled, said));
    if (!paidOff) return count;
    if (!shortened && months != null) return max(count, months!);
    return count + _count.ahead;
  }

  /// Whether nothing is owed (review 99, 2 and 7): what the bank is owed
  /// ([owedTruly], review 103, 2), not the book, whose repayments booked
  /// whole took their interest off it too; overpaid reads as nothing.
  bool get paidOff {
    final truly = owedTruly;
    // A few dollars of rounding left by repayments booked whole are no
    // period (the slack of a period paid ahead, review 103, 3).
    return truly != null && truly <= _settleSlack;
  }

  /// The periods paid ahead and held for their payment days (預繳, D151):
  /// each is settled once its payment day comes. None once paid off, and
  /// never more than the periods left.
  int get paidAhead {
    if (paidOff) return 0;
    final term = months;
    final ahead = _count.ahead;
    return term == null || shortened
        ? ahead
        : min(ahead, max(0, term - periodsPaid));
  }

  /// While periods are held ahead ([paidAhead]), what the repayment that
  /// paid them ahead paid beyond them, counted as principal paid ahead
  /// (降低月付金, review 103, 5); none otherwise.
  int get prepaidBeside => paidAhead == 0 ? 0 : _count.prepaid;

  /// [settledPeriods] of this loan, worked out once for it (review 99, 9):
  /// it is immutable, and each figure of its page reads the count.
  LoanCount get _count => _counts[this] ??= _countNow;

  /// [settledPeriods] of this loan: with an [anchor], from it; without,
  /// as [loanCount] reads it.
  LoanCount get _countNow {
    final day = dayOf(today);
    final tagged = _tagged;
    final count = _from;
    if (count == null) return _inferred(tagged);
    final from = dayOf(count.asOf);
    // Interest only: the calendar, as without the person's count (review
    // 103, 4; D151.8): principal paid back is no period, and a plain
    // interest payment pays its day's.
    if (repay == LoanRepay.interest) {
      final yesterday = day.subtract(const Duration(days: 1));
      return (
        settled: max(count.periods, _dueBy(yesterday)),
        ahead: 0,
        held: 0,
        prepaid: 0,
      );
    }
    final repayments = [
      for (final r in tagged)
        if (!r.day.isBefore(from) && !r.day.isAfter(day)) r,
    ];
    return settledPeriods(
      count: count.periods,
      // What the bank was owed as the person's count began: repayments
      // booked whole since paid interest too (review 103).
      owing: max(0, _owedBefore(from)),
      repayments: repayments,
      due: _dueBy,
      today: day,
      rate: rate,
      months: months ?? 0,
      repay: repay,
      keepFrom: prepay?.on,
      keep: shortened ? prepay!.keep : null,
      paidOff: paidOff,
    );
  }

  int _capped(int count) =>
      months == null || shortened ? count : min(count, months!);

  /// The periods due by [day], [day] among them: the payment days come by
  /// it from [start]; with an [anchor], never fewer than the person's
  /// count and the payment days after its day (on [start]'s days of the
  /// month, or a month on from its day without one): the person's count
  /// takes in the periods due by its day.
  int _dueBy(DateTime day) {
    final first = _first;
    final calendar = first == null ? 0 : dueDaysBy(first, day);
    final count = _from;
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
    // Of the repayments alike on a day, those beyond the ones that say
    // none say a period.
    final saying = <(DateTime, int, bool), int>{};
    for (final (list, isWhole) in [(paid, false), (whole, true)]) {
      for (final p in list) {
        final key = (dayOf(p.day), p.amount, isWhole);
        saying[key] = (saying[key] ?? 0) + 1;
      }
    }
    for (final MapEntry(:key, :value) in plain.entries) {
      saying[key] = (saying[key] ?? 0) - value;
    }
    final tagged = <LoanRepayment>[];
    for (final (list, isWhole) in [(paid, false), (whole, true)]) {
      for (final p in list) {
        final on = dayOf(p.day);
        if (on.isAfter(day)) continue;
        final key = (on, p.amount, isWhole);
        int? period;
        if ((saying[key] ?? 0) > 0) {
          if (said[on] case final periods? when periods.isNotEmpty) {
            saying[key] = saying[key]! - 1;
            period = periods.removeAt(0);
          }
        }
        tagged.add((day: on, amount: p.amount, whole: isWhole, period: period));
      }
    }
    // By day, a day's periods said first: the next period follows them.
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
  /// slack as [prepaidBy] allows; at least one. Those paid ahead are
  /// passed over (review 99, 5).
  int periodsCoveredBy(int principal) {
    final periods = schedule;
    if (periods == null || repay == LoanRepay.interest) return 1;
    var asked = 0;
    var n = 0;
    for (final p in periods.skip(paidAhead)) {
      if (asked + p.principal > principal + p.principal ~/ 10) break;
      asked += p.principal;
      n++;
    }
    return max(1, n);
  }

  LoanCount _inferred(List<LoanRepayment> tagged) {
    final first = _first;
    final term = months;
    if (first == null || term == null) {
      return (settled: 0, ahead: 0, held: 0, prepaid: 0);
    }
    return loanCount(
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
      paidOff: paidOff,
    );
  }

  /// The period a repayment made now pays: the first not yet paid nor
  /// paid ahead (review 99, 5).
  int get nextPeriod => periodsPaid + paidAhead + 1;

  /// The day the next payment is due, [today] or after: the payment day
  /// of [nextPeriod], so past the periods paid ahead; when that day went
  /// by unpaid, the next one still to come. The person's count places the
  /// periods after its own day, as [_dueBy] reads it: a loan paid for
  /// years before the book has its [start] from the first payment booked,
  /// which is not its first period. Null without a [start], when no day
  /// of the month is known, and with nothing left to pay.
  DateTime? get nextPaymentDay {
    final first = _first;
    if (first == null || thisPeriod == null) return null;
    var n = nextPeriod;
    if (_from case final count?) {
      n = min(n, dueDaysBy(first, dayOf(count.asOf)) + n - count.periods);
    }
    final yesterday = dayOf(today).subtract(const Duration(days: 1));
    return paymentDay(first, max(n, dueDaysBy(first, yesterday) + 1));
  }

  /// The payment days come before [today] that [periodsPaid] does not
  /// cover; never below nothing, none once paid off, and none past the
  /// term's last (review 99, 9).
  int get overdue {
    final yesterday = dayOf(today).subtract(const Duration(days: 1));
    if ((start == null && anchor == null) || paidOff) return 0;
    var due = _dueBy(yesterday);
    if (months case final term? when !shortened) due = min(due, term);
    return max(0, due - periodsPaid);
  }

  /// What is owed as the bank has it (review 78, 3): [owed], plus the
  /// interest that payments booked whole (before D131) took off it as if
  /// it were principal, estimated month by month from what was owed
  /// before each.
  int? get owedTruly {
    final now = owed;
    if (now == null) return null;
    // Overpaid reads as nothing owed, in the app and the kernel alike
    // (review 99, 7): the result, not the book, is held at nothing, so
    // repayments booked whole whose interest took the book below nothing
    // still leave what the bank is owed (review 103, 2).
    return max(0, _owedBefore(null));
  }

  /// What the bank was owed before the repayments on or after [from]
  /// ([owedTruly] for none): the book's owed and every repayment paid
  /// back, less the principal of those before [from], those booked whole
  /// with their interest estimated month by month from what was owed.
  int _owedBefore(DateTime? from) {
    final now = owed ?? 0;
    final booked = [
      for (final p in paid) (day: p.day, amount: p.amount, whole: false),
      for (final p in whole) (day: p.day, amount: p.amount, whole: true),
    ]..sort((a, b) => a.day.compareTo(b.day));
    var balance = now;
    for (final p in booked) {
      balance += p.amount;
    }
    final yearly = BigInt.from(
      whole.isEmpty || repay == LoanRepay.interest ? 0 : rate ?? 0,
    );
    // A month's interest once, however many transfers within a week it
    // was paid in (review 84, 6: a payment booked whole in two parts);
    // one paid weeks apart, a payment ahead, is a month's of its own.
    DateTime? group;
    var interestLeft = 0;
    for (final p in booked) {
      if (from != null && !dayOf(p.day).isBefore(from)) break;
      var interest = 0;
      if (p.whole) {
        final day = dayOf(p.day);
        if (group == null || day.difference(group).inDays > 7) {
          group = day;
          interestLeft = roundedQuotient(
            BigInt.from(max(0, balance)) * yearly,
            monthlyRateDivisor,
            loanInterestRounding,
          ).toInt();
        }
        interest = min(p.amount, interestLeft);
        interestLeft -= interest;
      }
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

  /// The months from here: what is still owed ([owedTruly]), and the
  /// principal held for periods paid ahead ([paidAhead], which a bank
  /// takes off only on their payment days), over the months not yet
  /// paid; with a shortened term ([shortened], D145) at
  /// the payment the bank keeps, until it is paid off. Null while a term
  /// is missing, or once it is over.
  List<LoanPeriod>? get schedule =>
      paidOff ? null : _scheduleAfter(periodsPaid, _count.held);

  List<LoanPeriod>? _scheduleAfter(int paid, [int plus = 0]) {
    final term = months;
    final owing = owedTruly;
    if (term == null) return null;
    final short = shortened;
    return loanSchedule(
      amount: owing == null ? null : owing + plus,
      rate: rate,
      months: short ? max(term - paid, longestKeptTerm) : term - paid,
      repay: repay,
      keep: short ? prepay!.keep : _keptAsTakenOut,
    );
  }

  /// Before a count ([counted]) of a loan partly paid back, the payment
  /// ([LoanRepay.even]) or the principal a month ([LoanRepay.principal])
  /// of the loan as taken out: what the bank still asks, as the page's
  /// 每月約 ([shownPlan]) has it. Spreading what is owed over the whole
  /// term again would ask less each month than the bank does, and the
  /// 記一筆還款 draft would split a repayment unlike the page. Null with a
  /// count, for a loan paying interest only, or for one owing no less
  /// than it borrowed (its first period, as the schedule already is).
  ///
  /// The same for a loan whose periods before the book are only reckoned
  /// ([_from]): how many there were is told by what was owed to within one,
  /// and what is left over a month too many or too few is not what the
  /// bank asks. Not once its terms changed or more than its payments was
  /// paid back, when what is left is spread over the months left.
  int? get _keptAsTakenOut {
    final reckoned = _reckoned;
    if (counted && !reckoned) return null;
    if (repay == LoanRepay.interest) return null;
    final amount = borrowed;
    final owing = owedTruly;
    if (amount == null || owing == null || owing >= amount) return null;
    if (reckoned && (since != null || prepay != null)) return null;
    final first = loanFirstPeriod(
      amount: amount,
      rate: rate,
      months: months,
      repay: repay,
    );
    if (first == null) return null;
    final kept = repay == LoanRepay.principal ? first.principal : first.payment;
    return reckoned && _paidBeyond(kept) ? null : kept;
  }

  /// Whether more was paid back since the first repayment booked than
  /// the periods paid since ask at [kept] a month: a lump paid ahead.
  bool _paidBeyond(int kept) {
    final count = _from!;
    final then = _owedBefore(dayOf(count.asOf));
    final periods = periodsPaid + paidAhead - count.periods;
    if (periods <= 0) return false;
    final asked = loanSchedule(
      amount: then,
      rate: rate,
      months: longestKeptTerm,
      repay: repay,
      keep: kept,
    )?.take(periods).toList();
    if (asked == null || asked.isEmpty) return false;
    return owedTruly! < asked.last.balance - asked.last.principal ~/ 2;
  }

  /// The period a repayment made now pays ([nextPeriod]), when the loan
  /// says it: with a count ([counted]), a period said by a repayment, or
  /// nothing paid back yet. Null for a loan partly paid back with
  /// neither, whose periods paid are not known or only reckoned: 記一筆還款 then proposes
  /// none rather than 第 1 期.
  int? get knownNextPeriod {
    if (_reckoned && marks.isEmpty) return null;
    if (counted || periodsPaid > 0) return nextPeriod;
    final amount = borrowed;
    final owing = owedTruly;
    if (amount == null || owing == null || owing >= amount) return nextPeriod;
    return null;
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

  /// The plan the loan's page shows (review 158, R158-8): [plan] once
  /// there is a count ([counted]); before it, the loan as taken out,
  /// [borrowed] over [months] at [rate] (review 53, 2). Null while a term
  /// is missing.
  LoanPlan? get shownPlan => counted
      ? plan
      : loanPlan(amount: borrowed, rate: rate, months: months, repay: repay);

  /// The payment the page writes beside [shownPlan]: for 本金平均, whose
  /// payment falls each month, the one a repayment made now pays
  /// ([thisPeriod], review 103), as 記一筆還款 drafts it; else the plan's
  /// first. Null with no [shownPlan].
  int? get shownPayment {
    final shown = shownPlan;
    if (shown == null) return null;
    if (repay != LoanRepay.principal) return shown.first;
    return thisPeriod?.payment ?? shown.first;
  }

  /// This month's payment, split into interest and principal (D131); the
  /// first month of the loan before any count. Past the periods paid ahead
  /// (review 99, 5): the first a repayment made now pays.
  LoanPeriod? get thisPeriod {
    final periods = schedule;
    if (periods == null || periods.isEmpty) return null;
    return periods[min(paidAhead, periods.length - 1)];
  }

  /// The principal beyond what [period] and the periods before it not yet
  /// paid ask, when a repayment of [principal] pays more than that by over
  /// a tenth (a prepayment, D145); null otherwise, or for a loan paying
  /// interest only.
  int? prepaidBy(int principal, int period) {
    final periods = schedule;
    if (periods == null || repay == LoanRepay.interest) return null;
    // The periods paid ahead are paid (review 99, 5).
    final paid = periodsPaid;
    final paidBefore = paid + paidAhead;
    var asked = 0;
    for (var k = paidBefore; k < max(period, paidBefore + 1); k++) {
      if (k - paid >= periods.length) break;
      asked += periods[k - paid].principal;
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

/// [repayments] by day, on one day those that say a period first, else
/// in the order given.
List<LoanRepayment> _byDay(List<LoanRepayment> repayments) {
  final indexed = [...repayments.indexed]
    ..sort((a, b) {
      final byDay = a.$2.day.compareTo(b.$2.day);
      if (byDay != 0) return byDay;
      final said =
          (a.$2.period == null ? 1 : 0) - (b.$2.period == null ? 1 : 0);
      return said != 0 ? said : a.$1 - b.$1;
    });
  return [for (final (_, r) in indexed) r];
}

/// Where a loan's count starts ([LoanProgress._basis]): the first payment
/// day its payment days are counted from, the count gone on from, and
/// whether that is reckoned rather than said.
typedef _Basis = ({DateTime? first, LoanAnchor? from, bool reckoned});

/// The basis of each [LoanProgress] read ([LoanProgress._basis]).
final _bases = Expando<_Basis>();

/// The count of each [LoanProgress] read ([LoanProgress._count]).
final _counts = Expando<LoanCount>();

/// What is left owed that reads as paid off: a few dollars of rounding.
const _settleSlack = 10;
