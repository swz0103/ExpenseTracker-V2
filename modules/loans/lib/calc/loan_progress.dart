import 'dart:math' show max, min;

import 'package:core/time/month_arithmetic.dart' show monthIndex;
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

  /// How many periods are paid by [today] (D144). The design:
  ///
  /// * With an [anchor], the count is the person's: the periods they said
  ///   were paid as its day began, then each repayment from that day on
  ///   (review 84, 7: on its day too, said or not, so a payment booked
  ///   the day the count is typed counts once, however it was booked).
  ///   One that says its period counts up to it (a period below the count
  ///   changes nothing). Those that say none (review 82, 1) count by the
  ///   month (review 84, 6): what they paid in a calendar month is held
  ///   against one period of the schedule as it stood before them
  ///   ([_periodsOf]), a payment booked whole against its payment and one
  ///   with its interest apart against its principal, and pays a period
  ///   for each whole period's worth, half a period's worth or more
  ///   rounding up. So a small extra is no period, a payment split in two
  ///   is one, and two periods paid at once are two. The month of the
  ///   last that pays the loan off pays at least its last period. On a
  ///   loan paying interest only they count for nothing (review 84, 8):
  ///   principal paid back is no period there. Nothing else is guessed
  ///   from days or amounts, so a late, early, split, whole or prepaid
  ///   payment, a rate change or a book opened mid-loan counts as it was
  ///   said.
  /// * Without one (a book before D144), the count is still inferred from
  ///   the payment days and amounts ([paymentsMade], a prepayment read as
  ///   one period once the loan has a choice of D145), with any period a
  ///   repayment says it paid as a floor; the loan's page asks for the
  ///   count (填入目前已繳期數，計算會更準).
  ///
  /// Never more than [months], but for a shortened term, which the
  /// balance ends ([shortened]).
  int get periodsPaid {
    final day = dayOf(today);
    final from = anchor == null ? null : dayOf(anchor!.asOf);
    final said = [
      for (final m in marks)
        if (!dayOf(m.day).isAfter(day) &&
            (from == null || !dayOf(m.day).isBefore(from)))
          m,
    ];
    if (from == null) {
      var count = _inferred;
      for (final m in said) {
        count = max(count, m.period);
      }
      return _capped(count);
    }
    final plain = [
      if (repay != LoanRepay.interest)
        for (final p in unmarked)
          if (!dayOf(p.day).isBefore(from) && !dayOf(p.day).isAfter(day)) p,
    ];
    // What each calendar month's repayments that say none paid.
    final months =
        <int, ({DateTime first, DateTime last, BigInt whole, BigInt apart})>{};
    for (final p in plain) {
      final on = dayOf(p.day);
      final key = monthIndex(on.year, on.month);
      final was = months[key];
      final amount = BigInt.from(p.amount);
      months[key] = (
        first: was == null || on.isBefore(was.first) ? on : was.first,
        last: was == null || on.isAfter(was.last) ? on : was.last,
        whole: (was?.whole ?? BigInt.zero) + (p.whole ? amount : BigInt.zero),
        apart: (was?.apart ?? BigInt.zero) + (p.whole ? BigInt.zero : amount),
      );
    }
    final steps =
        <
          ({
            DateTime day,
            int? period,
            ({DateTime first, DateTime last, BigInt whole, BigInt apart})?
            month,
            int at,
          })
        >[
          for (final m in said)
            (day: dayOf(m.day), period: m.period, month: null, at: 0),
          for (final m in months.values)
            (day: m.first, period: null, month: m, at: 1),
        ];
    // By day, a month's repayments that say none from its first, and on
    // one day the periods said first: the next period follows them.
    steps.sort((a, b) {
      final byDay = a.day.compareTo(b.day);
      return byDay != 0 ? byDay : a.at - b.at;
    });
    // The month of the last repayment of a loan paid off pays its last
    // period, however little it paid.
    final paidOff = (owedTruly ?? 1) <= 0;
    var count = anchor!.periods;
    for (final (i, s) in steps.indexed) {
      if (s.period case final period?) {
        count = max(count, period);
        continue;
      }
      final n = _periodsOf(s.month!, count);
      count += paidOff && i == steps.length - 1 ? max(1, n) : n;
    }
    return _capped(count);
  }

  int _capped(int count) =>
      months == null || shortened ? count : min(count, months!);

  /// The periods a month's repayments that say none pay ([periodsPaid],
  /// review 84, 6), [count] paid before them: what they paid as a
  /// fraction of the period they meet, as the schedule stood as the month
  /// began (what was owed then: what is owed now and every repayment
  /// since; the larger, for a shortened term, of that and the period at
  /// the payment kept),
  /// those booked whole against its payment and the others against its
  /// principal, rounded half up; never more than the periods left then.
  int _periodsOf(
    ({DateTime first, DateTime last, BigInt whole, BigInt apart}) month,
    int count,
  ) {
    final now = owedTruly;
    final term = months;
    if (now == null || term == null) return 1;
    final day = dayOf(today);
    var then = now;
    for (final p in [...paid, ...whole]) {
      final on = dayOf(p.day);
      if (!on.isBefore(month.first) && !on.isAfter(day)) then += p.amount;
    }
    // Over the months left; for a shortened term also at the payment
    // kept, which may stand for months before its day or not (an earlier
    // choice is not kept): the larger period of the two, as reading a
    // period too small would count periods never paid.
    final spread = loanSchedule(
      amount: then,
      rate: rate,
      months: term - count,
      repay: repay,
    );
    final atKeep = shortened
        ? loanSchedule(
            amount: then,
            rate: rate,
            months: max(term - count, _longest),
            repay: repay,
            keep: prepay!.keep,
          )
        : null;
    final left =
        atKeep != null &&
            (spread == null || atKeep.first.principal > spread.first.principal)
        ? atKeep
        : spread;
    final period = left?.first;
    final principal = BigInt.from(period?.principal ?? 0);
    final payment = BigInt.from(period?.payment ?? 0);
    if (principal <= BigInt.zero || payment <= BigInt.zero) return 1;
    // round(whole / payment + apart / principal), half up.
    final worth = month.whole * principal + month.apart * payment;
    final per = principal * payment;
    // Never more periods than were left to pay.
    return min(
      ((worth * BigInt.two + per) ~/ (per * BigInt.two)).toInt(),
      left!.length,
    );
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
      prepays: prepay != null,
      keep: shortened ? prepay!.keep : null,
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
