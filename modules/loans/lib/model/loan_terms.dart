import '../calc/loan_plan.dart' show LoanRepay;

export '../calc/loan_plan.dart' show LoanRepay;

/// What a loan costs and how it is paid: its yearly interest in
/// hundredths of a percent (215 is 2.15%), how many months it runs, how
/// it is paid back, the account it is paid from and the day of its first
/// payment ([start], D131: the months gone are counted from it); each
/// null when not given.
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
  });

  final int? rate;
  final int? months;
  final LoanRepay? repay;
  final String? payFrom;
  final DateTime? start;

  /// Whether nothing is given, so the account keeps no terms.
  bool get isEmpty =>
      rate == null &&
      months == null &&
      repay == null &&
      payFrom == null &&
      start == null;
}
