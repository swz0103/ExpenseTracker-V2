// Review 86, R86-4: the app's ledger hands over what the book says of a
// loan (LoanStanding); LoanProgress.of counts from it exactly as from the
// same facts given one by one.
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:ledger_loans/src/calc/loan_progress.dart';

void main() {
  test('a progress made of a standing keeps every one of its facts', () {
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

  test('a progress made of a standing counts as worked out by hand', () {
    // 120,000 at no interest over 12 months, first paid 1/5; the person
    // said 6 periods paid as of 7/1, and 60,000 is owed.
    final of = LoanProgress.of(
      LoanStanding(
        owed: 60000,
        rate: 0,
        months: 12,
        repay: LoanRepay.even,
        start: DateTime.utc(2025, 1, 5),
        today: DateTime.utc(2025, 7, 10),
        anchor: (periods: 6, asOf: DateTime.utc(2025, 7, 1)),
        borrowed: 120000,
      ),
    );
    // Six paid; 7/5, the seventh payment day, has come unpaid.
    expect((of.periodsPaid, of.nextPeriod, of.overdue), (6, 7, 1));
    // 60,000 over the six months left: 10,000 each, nothing of interest.
    expect(of.plan, (first: 10000, last: 10000, interest: 0));
    expect(of.schedule!.map((p) => p.balance), [
      50000,
      40000,
      30000,
      20000,
      10000,
      0,
    ]);
  });
}
