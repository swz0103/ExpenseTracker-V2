import '../calc/loan_plan.dart' show LoanRepay;
import '../calc/loan_progress.dart' show LoanAnchor, LoanPrepayChoice;

export '../calc/loan_plan.dart' show LoanRepay;
export '../calc/loan_progress.dart'
    show LoanAnchor, LoanPrepay, LoanPrepayChoice;

/// What a loan costs and how it is paid: its yearly interest in
/// hundredths of a percent (215 is 2.15%), how many months it runs, how
/// it is paid back, the account it is paid from and the day of its first
/// payment ([start], D131: the months gone are counted from it), the day
/// its rate, months or way of paying back last changed ([changedOn],
/// review 76, 2: the payments before it count by the calendar, those
/// after by amounts at the terms now), the periods the person said were
/// paid ([anchor], D144) and what the last prepayment chose ([prepay],
/// D145); each null when not given.
///
/// Kept by the loans module, by the loan account's id (D142): the
/// account itself knows nothing of them.
final class LoanTerms {
  const LoanTerms({
    this.rate,
    this.months,
    this.repay,
    this.payFrom,
    this.start,
    this.changedOn,
    this.anchor,
    this.prepay,
  });

  final int? rate;
  final int? months;
  final LoanRepay? repay;
  final String? payFrom;
  final DateTime? start;
  final DateTime? changedOn;
  final LoanAnchor? anchor;
  final LoanPrepayChoice? prepay;

  /// What [prepay] was kept for (review 78, 6): the rate, months and way
  /// of paying back, as one word. Read back beside terms an older app
  /// changed without knowing of it, it differs, and the choice is then
  /// unknown. [changedOn] is not sealed (review 82, 5): an app that
  /// knows it but not the seal writes it right.
  String get seal => '${rate ?? ''}/${months ?? ''}/${repay?.name ?? ''}';

  /// These terms, with [prepay] dropped as unknown when [kept], the
  /// [seal] they were written with, is not theirs.
  LoanTerms sealedAs(String? kept) => kept == null || kept == seal
      ? this
      : LoanTerms(
          rate: rate,
          months: months,
          repay: repay,
          payFrom: payFrom,
          start: start,
          changedOn: changedOn,
          anchor: anchor,
        );

  /// Whether nothing is given, so the account keeps no terms.
  bool get isEmpty =>
      rate == null &&
      months == null &&
      repay == null &&
      payFrom == null &&
      start == null &&
      changedOn == null &&
      anchor == null &&
      prepay == null;
}
