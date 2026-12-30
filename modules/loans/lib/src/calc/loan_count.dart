import 'dart:math' show max, min;

import 'package:core/time/utc_days.dart' show dayOf;
import 'package:ledger_accounts/model/loan_terms.dart' show LoanRepay;

import 'loan_plan.dart';

/// A repayment as the count reads it: its day, what it paid in, whether
/// it was booked whole (its interest inside, no fee apart), and the
/// period it says it paid, if any.
typedef LoanRepayment = ({DateTime day, int amount, bool whole, int? period});

/// How far ahead of a payment day a repayment still pays that day's
/// period: one paid early, up to half a month.
const settleAhead = Duration(days: 15);

/// The most periods a repayment that says none holds ahead: one
/// beyond is a prepayment.
const holdAhead = 2;

/// Where a loan's count stands ([settledPeriods]): the periods settled,
/// and the periods paid ahead and held for their payment days (預繳),
/// with the principal held for them; and, while they are held, what the
/// repayment that paid them ahead paid beyond them as a prepayment
/// (`prepaid`: 預繳 1 期，其餘 9,000 提前還本金).
typedef LoanCount = ({int settled, int ahead, int held, int prepaid});

/// The count of a loan's periods paid. Periods paid are the
/// payment days the person has settled. One rule, for a loan with the
/// person's own count (目前已繳幾期) and one without:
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
///   as its answer chose (縮短年限 or 降低月付金); one that says a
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
///   or the payment kept from the day 縮短年限 was answered.
/// * The periods due by a day are the payment days come by it; with the
///   person's count, never fewer than their count and the payment days
///   after its day, so a loan whose first payment booked is not its
///   first payment counts on from the person's count.
/// * On a loan paying interest only, principal paid back settles no
///   period: the count is the calendar's, from the person's count when
///   given, or a period said beyond it.
/// * A loan paid off is paid: its last repayment pays every period left
///   (`LoanProgress.periodsPaid`).
///
/// Returns the count from [count], what was owed then being [owing], by
/// [repayments] in the order of their days, by [today]; [due] gives the
/// periods due by a day, inclusive, and [terms] what each asks.
LoanCount settledPeriods({
  required int count,
  required int owing,
  required Iterable<LoanRepayment> repayments,
  required int Function(DateTime day) due,
  required DateTime today,
  required CountTerms terms,
  bool paidOff = false,
}) {
  final walk = _CountWalk(count, owing, due, terms);
  final all = repayments.toList();
  for (final (i, r) in all.indexed) {
    walk.take(r, paysOff: paidOff && i == all.length - 1);
  }
  return walk.countBy(dayOf(today));
}

/// What a loan's periods are worked out on, as they are counted.
final class CountTerms {
  const CountTerms({
    required this.rate,
    required this.months,
    required this.repay,
    this.keepFrom,
    this.keep,
  });

  final int? rate;
  final int months;
  final LoanRepay repay;

  /// The payment kept for a shortened term, from [keepFrom] on.
  final int? keep;
  final DateTime? keepFrom;

  /// The period after [gone] of them, [owing] being owed then, as it is
  /// asked on [day].
  LoanPeriod? after(int gone, {required int owing, required DateTime day}) {
    final from = keepFrom;
    final kept = keep != null && from != null && !day.isBefore(dayOf(from));
    final left = months - gone;
    return loanFirstPeriod(
      amount: owing,
      rate: rate,
      months: kept ? max(left, longestKeptTerm) : left,
      repay: repay,
      keep: kept ? keep : null,
    );
  }
}

/// [settledPeriods] as it goes through the repayments.
final class _CountWalk {
  _CountWalk(this._settled, this._owed, this._due, this._terms);

  final int Function(DateTime day) _due;
  final CountTerms _terms;
  int _settled;
  int _owed;

  /// Principal paid toward the next period, and its interest paid, of a
  /// payment that fell short.
  var _credit = 0;
  var _interestPaid = 0;

  /// The principal of each period paid ahead, held for its payment day.
  final _ahead = <int>[];

  /// What the repayment that last paid periods ahead paid beyond them.
  var _beside = 0;

  /// The count once the periods held for the days up to [day] are paid.
  LoanCount countBy(DateTime day) {
    _takeAheadBy(day);
    return (
      settled: _settled,
      ahead: _ahead.length,
      held: _heldAhead,
      prepaid: _ahead.isEmpty ? 0 : _beside,
    );
  }

  int get _heldAhead => _ahead.fold(0, (sum, p) => sum + p);

  /// Settles the first period held with what was held for it.
  void _takeOneAhead() {
    _owed -= _ahead.removeAt(0);
    _settled++;
  }

  /// The periods paid ahead whose payment days have come by [day].
  void _takeAheadBy(DateTime day) {
    while (_ahead.isNotEmpty && _settled < _due(day)) {
      _takeOneAhead();
    }
  }

  LoanPeriod? _next(DateTime day) =>
      _terms.after(_settled, owing: _owed + _credit, day: day);

  /// Counts [r], after those before it; [paysOff] for the last one of a
  /// loan paid off.
  void take(LoanRepayment r, {required bool paysOff}) {
    final day = dayOf(r.day);
    _takeAheadBy(day);
    if (r.period case final said?) {
      _settleTo(said, r, day);
      return;
    }
    var money = r.amount;
    if (_terms.repay != LoanRepay.interest) {
      money = _settleDue(money, day, whole: r.whole);
      money = _payAhead(money, day, whole: r.whole);
    }
    // The last repayment of a loan paid off pays its last period, what
    // the count reckoned owed then aside.
    if (paysOff &&
        _settled < _due(day.add(settleAhead)) &&
        money + _credit > 0) {
      _settled++;
      _credit = 0;
      money = 0;
    }
    // A prepayment: principal paid ahead, no period.
    _owed -= money;
  }

  /// Settles every period up to the one [r] says it paid.
  void _settleTo(int said, LoanRepayment r, DateTime day) {
    // The periods held ahead up to the one it says are paid by what was
    // held for them, not again by this.
    while (_ahead.isNotEmpty && _settled < said) {
      _takeOneAhead();
    }
    // Its interest, for each period it settles, when booked whole.
    final each = _next(day)?.interest ?? 0;
    final int interest = r.whole
        ? min(r.amount, each * max(1, said - _settled))
        : 0;
    _owed -= r.amount - interest;
    if (said > _settled) {
      _settled = said;
      _credit = 0;
      _interestPaid = 0;
    }
  }

  /// Settles, in order, each period whose payment day has come by [day]
  /// or comes within half a month of it, with [money]: what is left.
  int _settleDue(int money, DateTime day, {required bool whole}) {
    var left = money;
    final dueBy = _due(day.add(settleAhead));
    while (_settled + _ahead.length < dueBy && left > 0) {
      if (_ahead.isNotEmpty) {
        // Due within half a month: what was held pays it now.
        _takeOneAhead();
        continue;
      }
      final period = _next(day);
      // A period that asks no principal (a kept payment below the
      // interest) is settled by none.
      if (period == null || period.principal <= 0) break;
      if (whole) {
        left -= _payInterest(period, left);
        if (_interestPaid < period.interest) break;
      }
      left = _payPrincipal(period, left);
    }
    return left;
  }

  /// Pays what is left of the interest of [period] with [money]: how much
  /// that took.
  int _payInterest(LoanPeriod period, int money) {
    final take = min(money, max(0, period.interest - _interestPaid));
    _interestPaid += take;
    return take;
  }

  /// Settles [period] with [money], a tenth short of it still the period,
  /// or carries it to the next payment: what is left.
  int _payPrincipal(LoanPeriod period, int money) {
    final need = period.principal - _credit;
    if (money + period.principal ~/ 10 < need) {
      _credit += money;
      _owed -= money;
      return 0;
    }
    final used = min(money, max(0, need));
    _owed -= used;
    _credit = 0;
    _interestPaid = 0;
    _settled++;
    return money - used;
  }

  /// Holds the whole periods [money] still pays, up to [holdAhead]: what
  /// is left; past [holdAhead] all of it, a prepayment whatever it holds,
  /// so the walk stops there.
  ///
  /// Each is measured as [_next] measures a period: against what is owed
  /// beyond the periods already held, at the payment kept for a shortened
  /// term, and only whole: a fraction of a period is the prepayment's, but
  /// for a slack of NT$10 or a hundredth of the payment.
  int _payAhead(int money, DateTime day, {required bool whole}) {
    final held = <int>[];
    var rest = money;
    var base = _owed - _heldAhead;
    while (rest > 0 && _ahead.length + held.length <= holdAhead) {
      final gone = _settled + _ahead.length + held.length;
      final period = _terms.after(gone, owing: base, day: day);
      if (period == null || period.principal <= 0) break;
      final worth = whole ? period.payment : period.principal;
      // A few dollars short of the app's estimate is still the period:
      // the bank's own figure rounds apart from ours.
      final slack = max(10, period.payment ~/ 100);
      if (rest + slack < worth) break;
      final paid = min(rest, worth);
      final principal = whole ? paid - period.interest : paid;
      held.add(min(period.principal, max(0, principal)));
      rest -= paid;
      base -= period.principal;
    }
    if (held.isEmpty || _ahead.length + held.length > holdAhead) return money;
    _ahead.addAll(held);
    _beside = rest;
    return rest;
  }
}
