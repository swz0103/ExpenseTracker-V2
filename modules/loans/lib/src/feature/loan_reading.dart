import 'package:design/display/date.dart';
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:shell/book.dart';

import '../calc/loan_progress.dart';
import '../model/words.dart';

/// How a loan is paid back, by the name the book keeps
/// ([BookAccount.repay]); 本息平均 when none is kept.
LoanRepay repayOf(String? name) =>
    LoanRepay.values.asNameMap()[name] ?? LoanRepay.even;

/// Where [loan], owing [owed], stands on [today] ([LoanProgress]): the one
/// count its page, its 每月約 and its 記一筆還款 draft read.
LoanProgress progressOf(BookAccount loan, int owed, DateTime today) =>
    LoanProgress(
      owed: owed,
      rate: loan.rate,
      months: loan.months,
      repay: repayOf(loan.repay),
      start: loan.start,
      today: today,
      anchor: switch ((loan.paidPeriods, loan.paidAsOf)) {
        (final int periods, final DateTime asOf) => (
          periods: periods,
          asOf: asOf,
        ),
        _ => null,
      },
      marks: loan.marks,
      unmarked: loan.unmarked,
      paid: loan.paid,
      whole: loan.paidWhole,
      since: loan.changedOn,
      borrowed: loan.principal,
      prepay: switch (loan.prepay) {
        final p? => switch (LoanPrepay.values.asNameMap()[p.kind]) {
          final kind? => (kind: kind, on: p.on, keep: p.keep),
          null => null,
        },
        null => null,
      },
      dueDay: loan.dueDay,
    );

/// The lines a loan says of itself, the same on its card and its page:
/// how it is paid back, the periods paid and held, and the next payment.
/// Each takes how money is written, so a line shown and the same line
/// read out are made from one figure.
final class LoanReading {
  LoanReading(this.loan, {required this.owed, required this.today})
    : progress = progressOf(loan, owed, today);

  final BookAccount loan;

  /// What is left on it, as a positive amount or nothing.
  final int owed;
  final DateTime today;
  final LoanProgress progress;

  /// How much of what was borrowed is paid back; null without the amount
  /// taken out, and nothing while more is owed than was borrowed.
  int? get repaid => switch (loan.principal) {
    final principal? => principal > owed ? principal - owed : 0,
    null => null,
  };

  /// The month's payment when the loan's terms give one, with what a
  /// prepayment chose (D145): what is still owed over the months left,
  /// once there is a count; before it, the loan as taken out (review 53,
  /// 2): [LoanProgress] decides which (review 158, R158-8).
  String? repayLine(String Function(int amount) money) {
    final payment = progress.shownPayment;
    if (payment == null) return null;
    final repay = repayOf(loan.repay);
    final line = repay == LoanRepay.principal
        // The period a repayment made now pays, past those held ahead,
        // as 記一筆還款 drafts it (review 103).
        ? LoansWords.thisMonth(repayName(repay), money(payment))
        : LoansWords.monthly(repayName(repay), money(payment));
    return switch (progress.prepay?.kind) {
      final kind? => LoansWords.prepaid(line, kind),
      null => line,
    };
  }

  /// The periods paid by the person's count (D144); none without one. A
  /// shortened term's months are what its balance leaves (review 82, 3).
  String? get periodsLine => switch ((loan.paidPeriods, progress.term)) {
    (final int _, final int term) => LoansWords.periodsPaid(
      '${progress.periodsPaid}',
      '$term',
    ),
    _ => null,
  };

  /// What is paid ahead and held for its payment day (D151), with what
  /// was prepaid beside it (review 103, 5).
  String? aheadLine(String Function(int amount) money) {
    final ahead = progress.paidAhead;
    if (ahead <= 0) return null;
    return switch (progress.prepaidBeside) {
      0 => LoansWords.paidAhead(ahead),
      final rest => LoansWords.paidAheadAndPrepaid(ahead, money(rest)),
    };
  }

  /// The next payment, its day and what the schedule asks then; none
  /// without the day of its first payment.
  String? nextLine(String Function(int amount) money) =>
      switch ((progress.nextPaymentDay, progress.thisPeriod?.payment)) {
        (final day?, final payment?) => LoansWords.nextPayment(
          formatDay(day, today: today),
          money(payment),
        ),
        _ => null,
      };
}
