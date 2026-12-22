import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:ledger_loans/src/feature/loan_reading.dart';
import 'package:shell/book.dart';

void main() {
  final today = DateTime.utc(2026, 10, 4);
  String money(int amount) => '<$amount>';

  test('how a loan is paid back, by the name kept', () {
    expect(repayOf('principal'), LoanRepay.principal);
    expect(repayOf(null), LoanRepay.even);
    expect(repayOf('?'), LoanRepay.even);
  });

  test('a loan with nothing given says nothing of itself', () {
    final reading = LoanReading(
      const BookAccount(
        id: 'car',
        name: '車貸',
        kind: AccountKind.loan,
        currency: 'TWD',
      ),
      owed: 1000,
      today: today,
    );
    expect(reading.repaid, isNull);
    expect(reading.repayLine(money), isNull);
    expect(reading.periodsLine, isNull);
    expect(reading.aheadLine(money), isNull);
    expect(reading.nextLine(money), isNull);
  });

  test('what is paid back: never below nothing, when more is owed than was '
      'borrowed', () {
    LoanReading owing(int owed) => LoanReading(
      const BookAccount(
        id: 'car',
        name: '車貸',
        kind: AccountKind.loan,
        currency: 'TWD',
        principal: 120000,
      ),
      owed: owed,
      today: today,
    );
    expect(owing(90000).repaid, 30000);
    expect(owing(125000).repaid, 0);
  });

  test('each line writes its amounts as asked; a next payment in another '
      'year says the year', () {
    final reading = LoanReading(
      BookAccount(
        id: 'car',
        name: '車貸',
        kind: AccountKind.loan,
        currency: 'TWD',
        principal: 120000,
        rate: 0,
        months: 12,
        repay: 'principal',
        start: DateTime.utc(2026, 9, 15),
        paidPeriods: 4,
        paidAsOf: DateTime.utc(2026, 12, 20),
      ),
      owed: 80000,
      today: DateTime.utc(2026, 12, 22),
    );
    // 120,000 over 12 months: 10,000 a month, four of them paid, the
    // last on 15 December.
    expect(reading.repayLine(money), '本金平均 · 本月 <10000>');
    expect(reading.periodsLine, '已繳 4／12 期');
    expect(reading.nextLine(money), '下次 2027/1/15 · <10000>');
  });
}
