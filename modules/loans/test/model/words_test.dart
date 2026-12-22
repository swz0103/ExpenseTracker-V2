import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/src/model/words.dart';

void main() {
  test('how a loan is paid back, as the form names it', () {
    expect(repayName(LoanRepay.even), '本息平均');
    expect(repayName(LoanRepay.principal), '本金平均');
    expect(repayName(LoanRepay.interest), '只繳息');
  });

  test('the words with something in them', () {
    expect(
      LoansWords.said('Amy', [LoansWords.owesAmount('1,200'), null, '最久 3 天']),
      'Amy，欠你 1,200，最久 3 天',
    );
    expect(LoansWords.together(['1 人', null, '最久 3 天']), '1 人 · 最久 3 天');
    expect(LoansWords.notCollected('2 筆', '最久 3 天'), '2 筆還沒收回 · 最久 3 天');
    expect(LoansWords.notCollected('1 筆', '期初就欠'), '1 筆還沒收回 · 期初就欠');
    expect(LoansWords.notCollected('1 筆', null), '1 筆還沒收回');
    expect(LoansWords.monthly('本息平均', '10,000'), '本息平均 · 每月約 10,000');
    expect(LoansWords.thisMonth('本金平均', '11,250'), '本金平均 · 本月 11,250');
    expect(
      LoansWords.prepaid('本息平均 · 每月約 5,053', LoanPrepay.shorten),
      '本息平均 · 每月約 5,053（縮短年限）',
    );
    expect(
      LoansWords.prepaid('本息平均 · 每月約 4,000', LoanPrepay.lower),
      '本息平均 · 每月約 4,000（降低月付金）',
    );
    expect(LoansWords.owingBody('Amy'), '要記一筆結清，再封存「Amy」嗎？');
    expect(LoansWords.deleteAsk('Amy'), '刪除「Amy」？');
    expect(
      [
        LoansWords.loanCount('1 筆'),
        LoansWords.oldest('3 天'),
        LoansWords.youOweThem('Amy'),
        LoansWords.ofAll('800'),
        LoansWords.owesAmount('800'),
        LoansWords.youOweAmount('300'),
        LoansWords.collectFrom('Amy'),
        LoansWords.peopleHeading('2 人'),
        LoansWords.settledPeople('1 人'),
        LoansWords.lastDealing('10/2'),
        LoansWords.loansHeading('1 筆'),
        LoansWords.leftAmount('1'),
        LoansWords.borrowedAmount('1'),
        LoansWords.repaid('25%'),
        LoansWords.nextPayment('10/15', '7,099'),
        LoansWords.payment('9/10'),
        LoansWords.from('銀行'),
      ],
      [
        '1 筆貸款',
        '最久 3 天',
        '你欠Amy',
        '共 800',
        '欠你 800',
        '你欠 300',
        '收回 Amy 欠的錢',
        '代墊 · 2 人',
        '已結清 1 人 ›',
        '上次往來 10/2',
        '貸款 · 1 筆',
        '尚欠 1',
        '原借 1',
        '已還 25%',
        '下次 10/15 · 7,099',
        '還款 9/10',
        '從 銀行',
      ],
    );
    expect(AdvanceWords.partlySettled, '部分收回');
  });
}
