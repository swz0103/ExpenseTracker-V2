import 'dart:math' show max, min;

import 'package:core/time/utc_days.dart' show dayOf;
import 'package:ledger_accounts/model/loan_terms.dart' show LoanRepay;

import 'loan_plan.dart';

/// A repayment as the count reads it: its day, what it paid in, whether
/// it was booked whole (its interest inside, no fee apart), and the
/// period it says it paid, if any (D144).
typedef LoanRepayment = ({DateTime day, int amount, bool whole, int? period});

/// How far ahead of a payment day a repayment still pays that day's
/// period (D151): one paid early, up to half a month.
const settleAhead = Duration(days: 15);

/// D151, the count of a loan's periods paid. Periods paid are the
/// payment days the person has settled. One rule, for a loan with the
/// person's own count (目前已繳幾期, D144) and one without:
///
/// * Where the count starts: with the person's count, the periods they
///   gave as its day began, and what was owed then; without one, the
///   payment days before the first repayment booked (or before the day
///   the terms last changed), as [paymentsMade] works them out.
/// * A repayment that says its period (記一筆還款, or 一般還款 of
///   several periods, which says the last it pays) settles every period
///   up to it: what it says is the count from then on, not a floor. What
///   it paid beyond those periods' principal is principal paid ahead; one
///   that says a period already settled pays principal only.
/// * A repayment that says none (an import, a CSV row, a recurring
///   booking, a plain 轉帳, the second part of a split payment) first
///   settles, in order, every period whose payment day has come by its
///   day or comes within half a month of it ([settleAhead]) and is not yet
///   settled, each with one period's worth: its principal, and for one
///   booked whole its interest first. What falls short of a period
///   carries to the next payment.
/// * Only what is left once every period due by then is settled is a
///   prepayment. A prepayment lowers what is owed and never settles a
///   period: the periods after it ask what is left over the months left
///   (降低月付金, the bank's usual reading, and the reading of a
///   prepayment with no answer), or the payment kept from the day
///   縮短年限 was answered (D145).
/// * The periods due by a day are the payment days come by it; with the
///   person's count, never fewer than their count and the payment days
///   since its day, so a loan whose first payment booked is not its
///   first payment counts on from the person's count.
/// * On a loan paying interest only, principal paid back settles no
///   period: only a period said, or the calendar for a loan with no
///   count of its own.
///
/// Returns the periods settled from [count], what was owed then being
/// [owing], by [repayments] in the order of their days; [due] gives the
/// periods due by a day, inclusive. [keep] is the payment kept for a
/// shortened term from [keepFrom] on. Once the loan is [paidOff], its last
/// repayment pays its last period.
int settledPeriods({
  required int count,
  required int owing,
  required Iterable<LoanRepayment> repayments,
  required int Function(DateTime day) due,
  required int? rate,
  required int months,
  required LoanRepay repay,
  DateTime? keepFrom,
  int? keep,
  bool paidOff = false,
}) {
  var settled = count;
  var owed = owing;
  // Principal paid toward the next period, and its interest paid, of a
  // payment that fell short.
  var credit = 0;
  var interestPaid = 0;
  LoanPeriod? next(DateTime day) {
    final kept =
        keep != null && keepFrom != null && !day.isBefore(dayOf(keepFrom));
    return loanFirstPeriod(
      amount: owed + credit,
      rate: rate,
      months: kept ? max(months - settled, 600) : months - settled,
      repay: repay,
      keep: kept ? keep : null,
    );
  }

  final all = repayments.toList();
  for (final (i, r) in all.indexed) {
    final day = dayOf(r.day);
    if (r.period case final said?) {
      // Its interest, for each period it settles, when booked whole.
      final period = next(day);
      final periods = max(1, said - settled);
      final interest = r.whole
          ? min(r.amount, (period?.interest ?? 0) * periods)
          : 0;
      owed -= r.amount - interest;
      if (said > settled) {
        settled = said;
        credit = 0;
        interestPaid = 0;
      }
      continue;
    }
    var money = r.amount;
    if (repay != LoanRepay.interest) {
      final dueBy = due(day.add(settleAhead));
      while (settled < dueBy && money > 0) {
        final period = next(day);
        if (period == null) break;
        if (r.whole && interestPaid < period.interest) {
          final take = min(money, period.interest - interestPaid);
          interestPaid += take;
          money -= take;
          if (interestPaid < period.interest) break;
        }
        final need = period.principal - credit;
        if (money + period.principal ~/ 10 >= need) {
          final used = min(money, max(0, need));
          money -= used;
          owed -= used;
          credit = 0;
          interestPaid = 0;
          settled++;
        } else {
          credit += money;
          owed -= money;
          money = 0;
        }
      }
    }
    // The last repayment of a loan paid off pays its last period, what
    // the count reckoned owed then aside.
    if (paidOff &&
        i == all.length - 1 &&
        settled < due(day.add(settleAhead)) &&
        money + credit > 0) {
      settled++;
      credit = 0;
      money = 0;
    }
    // A prepayment: principal paid ahead, no period.
    owed -= money;
  }
  return settled;
}
