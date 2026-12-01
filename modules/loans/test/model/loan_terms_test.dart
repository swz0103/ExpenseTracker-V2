import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/model/loan_terms.dart';

void main() {
  test('terms with nothing given are empty; any one given is not', () {
    expect(const LoanTerms().isEmpty, isTrue);
    expect(const LoanTerms(rate: 0).isEmpty, isFalse);
    expect(const LoanTerms(months: 12).isEmpty, isFalse);
    expect(const LoanTerms(repay: LoanRepay.even).isEmpty, isFalse);
    expect(const LoanTerms(payFrom: 'bank').isEmpty, isFalse);
    expect(LoanTerms(start: DateTime.utc(2026)).isEmpty, isFalse);
  });
}
