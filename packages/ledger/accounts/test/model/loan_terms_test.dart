import 'package:test/test.dart';
import 'package:ledger_accounts/model/loan_terms.dart';

void main() {
  test('terms with nothing given are empty; any one given is not', () {
    expect(const LoanTerms().isEmpty, isTrue);
    expect(const LoanTerms(rate: 0).isEmpty, isFalse);
    expect(const LoanTerms(months: 12).isEmpty, isFalse);
    expect(const LoanTerms(repay: LoanRepay.even).isEmpty, isFalse);
    expect(const LoanTerms(payFrom: 'bank').isEmpty, isFalse);
    expect(LoanTerms(start: DateTime.utc(2026)).isEmpty, isFalse);
    expect(LoanTerms(changedOn: DateTime.utc(2026)).isEmpty, isFalse);
    expect(
      LoanTerms(anchor: (periods: 3, asOf: DateTime.utc(2026))).isEmpty,
      isFalse,
    );
    expect(
      LoanTerms(
        prepay: (kind: LoanPrepay.lower, on: DateTime.utc(2026), keep: null),
      ).isEmpty,
      isFalse,
    );
  });

  test('review 78, 6: a prepayment kept for other terms is unknown; the '
      'change day is not sealed (review 82, 5)', () {
    final day = DateTime.utc(2026, 3, 1);
    final terms = LoanTerms(
      rate: 215,
      months: 240,
      repay: LoanRepay.even,
      payFrom: 'bank',
      start: day,
      changedOn: day,
      anchor: (periods: 4, asOf: day),
      prepay: (kind: LoanPrepay.shorten, on: day, keep: 5000),
    );
    expect(terms.seal, '215/240/even');
    expect(const LoanTerms().seal, '//');
    expect(terms.sealedAs(null), same(terms));
    expect(terms.sealedAs('215/240/even'), same(terms));
    final stale = terms.sealedAs('200/240/even');
    expect((stale.changedOn, stale.prepay), (day, null));
    expect(
      (stale.rate, stale.months, stale.repay, stale.payFrom, stale.start),
      (215, 240, LoanRepay.even, 'bank', day),
    );
    expect(stale.anchor, (periods: 4, asOf: day));
  });

  test('a standing keeps what the book says of a loan, with no marks, '
      'payments or choice unless given', () {
    final today = DateTime.utc(2026, 5, 1);
    final s = LoanStanding(
      owed: 1000,
      rate: 215,
      months: 12,
      repay: LoanRepay.even,
      start: DateTime.utc(2026),
      today: today,
    );
    expect(
      (s.owed, s.rate, s.months, s.repay),
      (1000, 215, 12, LoanRepay.even),
    );
    expect((s.start, s.today), (DateTime.utc(2026), today));
    expect([s.marks, s.unmarked, s.paid, s.whole], everyElement(isEmpty));
    expect([s.anchor, s.since, s.borrowed, s.prepay], everyElement(isNull));
  });
}
