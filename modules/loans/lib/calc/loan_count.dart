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

/// The most periods a repayment that says none holds ahead (D151): one
/// beyond is a prepayment.
const holdAhead = 2;

/// Where a loan's count stands ([settledPeriods]): the periods settled,
/// and the periods paid ahead and held for their payment days (預繳),
/// with the principal held for them; and, while they are held, what the
/// repayment that paid them ahead paid beyond them as a prepayment
/// (`prepaid`, review 103, 5: 預繳 1 期，其餘 9,000 提前還本金).
typedef LoanCount = ({int settled, int ahead, int held, int prepaid});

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
///   up to it (those held ahead for it first: their money pays them): what
///   it says is the count from then on, not a floor. What
///   it paid beyond those periods' principal is principal paid ahead,
///   as its answer chose (縮短年限 or 降低月付金, D145); one that says a
///   period already settled pays principal only.
/// * A repayment that says none (an import, a CSV row, a recurring
///   booking, a plain 轉帳, the second part of a split payment) first
///   settles, in order, every period whose payment day has come by its
///   day or comes within half a month of it ([settleAhead]) and is not yet
///   settled, each with one period's worth: its principal, and for one
///   booked whole its interest first. What falls short of a period
///   carries to the next payment.
/// * What is left after that, in whole periods, is paid ahead (預繳, the
///   owner's decision): a Taiwanese bank holds it and takes it on the
///   payment days, so each period it pays is settled once its payment day
///   comes, in order, and what is owed falls then, not before. At most
///   [holdAhead] periods are held so. More than that, with no answer, is
///   a lump, not periods paid ahead (an import of 200,000 is not dozens
///   of future periods): all of it is a prepayment, 降低月付金. What is
///   left short of a whole period is a prepayment too.
/// * A prepayment lowers what is owed and never settles a period: the
///   periods after it ask what is left over the months left (降低月付金),
///   or the payment kept from the day 縮短年限 was answered (D145).
/// * The periods due by a day are the payment days come by it; with the
///   person's count, never fewer than their count and the payment days
///   after its day, so a loan whose first payment booked is not its
///   first payment counts on from the person's count.
/// * On a loan paying interest only, principal paid back settles no
///   period: the count is the calendar's, from the person's count when
///   given (review 103, 4), or a period said beyond it.
/// * A loan paid off is paid: its last repayment pays every period left
///   (`LoanProgress.periodsPaid`, review 99, 2).
///
/// Returns the count from [count], what was owed then being [owing], by
/// [repayments] in the order of their days, by [today]; [due] gives the
/// periods due by a day, inclusive. [keep] is the payment kept for a
/// shortened term from [keepFrom] on.
LoanCount settledPeriods({
  required int count,
  required int owing,
  required Iterable<LoanRepayment> repayments,
  required int Function(DateTime day) due,
  required DateTime today,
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
  // The principal of each period paid ahead, held for its payment day.
  final ahead = <int>[];
  // What the repayment that last paid periods ahead paid beyond them.
  var beside = 0;
  LoanPeriod? next(DateTime day) {
    final kept =
        keep != null && keepFrom != null && !day.isBefore(dayOf(keepFrom));
    return loanFirstPeriod(
      amount: owed + credit,
      rate: rate,
      months: kept ? max(months - settled, longestKeptTerm) : months - settled,
      repay: repay,
      keep: kept ? keep : null,
    );
  }

  // The periods paid ahead whose payment days have come by [day].
  void takeAhead(DateTime day) {
    while (ahead.isNotEmpty && settled < due(day)) {
      owed -= ahead.removeAt(0);
      settled++;
    }
  }

  final all = repayments.toList();
  for (final (i, r) in all.indexed) {
    final day = dayOf(r.day);
    takeAhead(day);
    if (r.period case final said?) {
      // The periods held ahead up to the one it says are paid by what was
      // held for them, not again by this (review 103, 1).
      while (ahead.isNotEmpty && settled < said) {
        owed -= ahead.removeAt(0);
        settled++;
      }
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
      while (settled + ahead.length < dueBy && money > 0) {
        if (ahead.isNotEmpty) {
          // Due within half a month: what was held pays it now.
          owed -= ahead.removeAt(0);
          settled++;
          continue;
        }
        final period = next(day);
        // A period that asks no principal (a kept payment below the
        // interest) is settled by none (review 99, 9).
        if (period == null || period.principal <= 0) break;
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
      // Whole periods left, paid ahead: held, up to [holdAhead]. Each is
      // measured as [next] measures a period: against what is owed beyond
      // the periods already held (review 99, 1), at the payment kept for a
      // shortened term (review 99, 3), and only whole: a fraction of a
      // period is the prepayment's (review 99, 6), but for a slack of
      // NT$10 or a hundredth of the payment (review 103, 3). Past [holdAhead] the
      // rest is a prepayment whatever it holds, so the walk stops there.
      final held = <int>[];
      var rest = money;
      var base = owed - ahead.fold<int>(0, (sum, p) => sum + p);
      final kept =
          keep != null && keepFrom != null && !day.isBefore(dayOf(keepFrom));
      while (rest > 0 && ahead.length + held.length <= holdAhead) {
        final left = months - settled - ahead.length - held.length;
        final period = loanFirstPeriod(
          amount: base,
          rate: rate,
          months: kept ? max(left, longestKeptTerm) : left,
          repay: repay,
          keep: kept ? keep : null,
        );
        if (period == null || period.principal <= 0) break;
        final worth = r.whole ? period.payment : period.principal;
        // A few dollars short of the app's estimate is still the period
        // (review 103, 3): the bank's own figure rounds apart from ours.
        final slack = max(10, period.payment ~/ 100);
        if (rest + slack < worth) break;
        final paidHere = min(rest, worth);
        final principal = r.whole ? paidHere - period.interest : paidHere;
        held.add(min(period.principal, max(0, principal)));
        rest -= paidHere;
        base -= period.principal;
      }
      if (held.isNotEmpty && ahead.length + held.length <= holdAhead) {
        ahead.addAll(held);
        money = rest;
        beside = rest;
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
  takeAhead(dayOf(today));
  return (
    settled: settled,
    ahead: ahead.length,
    held: ahead.fold(0, (sum, p) => sum + p),
    prepaid: ahead.isEmpty ? 0 : beside,
  );
}
