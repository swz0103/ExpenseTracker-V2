// Review 86, R86-4: the app's ledger hands over what the book says of a
// loan (LoanStanding); LoanProgress.of counts from it exactly as from the
// same facts given one by one.
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:ledger_loans/src/calc/loan_progress.dart';

void main() {
  test('a progress made of a standing counts as one made of its facts', () {
    final start = DateTime.utc(2025, 1, 5);
    final today = DateTime.utc(2025, 7, 10);
    final paid = [
      for (var m = 0; m < 6; m++)
        (day: DateTime.utc(2025, 1 + m, 5), amount: 8000),
    ];
    final standing = LoanStanding(
      owed: 52000,
      rate: 215,
      months: 12,
      repay: LoanRepay.even,
      start: start,
      today: today,
      anchor: (periods: 5, asOf: DateTime.utc(2025, 6, 1)),
      marks: [(day: DateTime.utc(2025, 6, 5), period: 6)],
      unmarked: [(day: DateTime.utc(2025, 7, 1), amount: 100, whole: true)],
      paid: paid,
      whole: paid,
      since: DateTime.utc(2025, 3, 1),
      borrowed: 100000,
      prepay: (
        kind: LoanPrepay.lower,
        on: DateTime.utc(2025, 4, 1),
        keep: null,
      ),
    );
    final of = LoanProgress.of(standing);
    final made = LoanProgress(
      owed: 52000,
      rate: 215,
      months: 12,
      repay: LoanRepay.even,
      start: start,
      today: today,
      anchor: standing.anchor,
      marks: standing.marks,
      unmarked: standing.unmarked,
      paid: paid,
      whole: paid,
      since: standing.since,
      borrowed: 100000,
      prepay: standing.prepay,
    );
    expect(of.periodsPaid, made.periodsPaid);
    expect(of.plan, made.plan);
    expect(
      (of.owed, of.rate, of.months, of.repay, of.start, of.today),
      (52000, 215, 12, LoanRepay.even, start, today),
    );
    expect(
      (of.anchor, of.since, of.borrowed, of.prepay),
      (standing.anchor, standing.since, 100000, standing.prepay),
    );
    expect(
      [of.marks, of.unmarked, of.paid, of.whole],
      [standing.marks, standing.unmarked, paid, paid],
    );
  });
}
