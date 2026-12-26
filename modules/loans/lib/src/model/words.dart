/// Every word the loans module says, in one place (rule B9 for a
/// module), with the words of where an advance stands (rule B7).
library;

import 'package:design/words/progress_words.dart' show ProgressWords;
import 'package:design/words/words.dart' show Words;
import 'package:ledger_accounts/model/loan_terms.dart'
    show LoanPrepay, LoanRepay;

/// The words of 代墊與借貸, of a person's page and of a loan's.
abstract final class LoansWords {
  /// The page's title, and its button on 更多.
  static const title = '代墊與借貸';
  static const addLoan = '新增貸款';
  static const loans = '貸款';

  /// 代墊與借貸 with no one paid for yet: what will stand here, over the
  /// button that starts it.
  static const noPeopleYet = '還沒幫人付過錢';

  /// In its place once everyone paid for has paid back (A56, G34).
  static const allSettled = '都還清了';

  /// 代墊與借貸 with no loan yet.
  static const noLoansYet = '房貸、信貸或車貸，按右上的＋新增';

  // Both ways, at the top of the page.
  static const owedToYou = '別人欠你';
  static const youOwe = '你還欠';
  static String loanCount(String count) => '$count貸款';

  /// What is said of someone or something on one line: 1 人 · 最久 3 天
  /// under 別人欠你, 欠你 1,200 · 最久 3 天 on a person's row.
  static String together(Iterable<String?> parts) => parts.nonNulls.join(' · ');

  // The page's two headings.
  static String peopleHeading(String count) => '${Words.lend} · $count';
  static String loansHeading(String count) => '$loans · $count';

  /// Opens the people who owe nothing now.
  static String settledPeople(String count) =>
      '${AdvanceWords.settled} $count ›';

  /// Opens the same page when only what was put away is on it.
  static String archivedOnes(String count) => '${Words.archivedHead} $count ›';

  /// 恢復 of someone or a loan put away, as a screen reader says it.
  static String bringBack(String name) => '${Words.unarchive} $name';

  /// The people who owe nothing, with nobody among them.
  static const noneSettled = '沒有已結清的人';

  /// When the last dealing with someone settled was.
  static String lastDealing(String day) => '上次往來 $day';

  /// Starts a payment for someone still to be picked; and the question
  /// whom, and what a new one is called.
  static const payForSomeone = '幫某人付錢';
  static const payForWhom = '幫誰付錢？';
  static const newPersonName = '對方的名字';

  // A person.
  static const nothingOwed = '沒有欠款';
  static String oldest(String days) => '最久 $days';

  /// In place of 最久 0 天, for what was lent today (UX-06).
  static const lentToday = '今天借出';

  /// A sum's age, lent today: not 0 天.
  static const today = Words.today;

  /// A person's row or a loan's card, read out: its name, then each thing
  /// it says of itself that there is.
  static String said(String name, Iterable<String?> parts) =>
      [name, ...parts.nonNulls].join('，');

  /// What someone owes: on their row, and of all of them on 更多.
  static String owesAmount(String amount) => '欠你 $amount';

  /// What is owed to someone who paid back more than they were lent.
  static String youOweAmount(String amount) => '你欠 $amount';
  static String youOweThem(String name) => '你欠$name';
  static const owesYou = '還欠你';
  static const nothingToCollect = '沒有待收回的';

  /// In place of an age, for what was owed from the start: no day is
  /// known for it (R136-2).
  static const sinceStart = Words.owedSinceStart;

  /// [count] sums still to collect, and the oldest's [age] (最久 3 天,
  /// 今天借出, 期初就欠) when it has one.
  static String notCollected(String count, String? age) =>
      age == null ? '$count還沒收回' : '$count還沒收回 · $age';
  static const rename = '改名';
  static String deleteAsk(String name) => '刪除「$name」？';
  static const stillOwed = '還沒收回';
  static const dealings = '往來紀錄';
  static const payFor = '幫忙付';
  static const collect = '收回';

  /// The 收回 on a person's row, read out: whose it is.
  static String collectFrom(String name) => '$collect $name 欠的錢';
  static String ofAll(String amount) => '共 $amount';
  static const noRecords = Words.noRecords;

  /// The person page's question before someone with money left is
  /// settled and archived, for [name], under the archive rule's words.
  static String owingBody(String name) => '要記一筆結清，再封存「$name」嗎？';

  // A loan.
  static const left = '尚欠';
  static String leftAmount(String amount) => '$left $amount';
  static const borrowed = '原借';
  static String borrowedAmount(String amount) => '$borrowed $amount';

  /// How much of it is paid back, as a share: 已還 28%.
  static String repaid(String share) => '${ProgressWords.repaid} $share';
  static String monthly(String repay, String amount) => '$repay · 每月約 $amount';

  /// 本金平均攤還: each month's payment is smaller, so this month's.
  static String thisMonth(String repay, String amount) => '$repay · 本月 $amount';

  /// After a prepayment (D145): the month's payment as the choice made
  /// then works it out, said with it.
  static String prepaid(String line, LoanPrepay kind) =>
      '$line（${prepayName(kind)}）';

  /// How many periods are paid (D144), as the person's count has it.
  static String periodsPaid(String paid, String months) => '已繳 $paid／$months 期';

  /// The next payment: its day and how much it asks.
  static String nextPayment(String day, String amount) => '下次 $day · $amount';

  /// The periods paid ahead and held for their payment days (D151).
  static String paidAhead(int periods) => '預繳 $periods 期';

  /// A repayment that paid [periods] ahead and more (review 103, 5): the
  /// rest, [amount], counted as principal paid ahead.
  static String paidAheadAndPrepaid(int periods, String amount) =>
      '預繳 $periods 期，其餘 $amount 提前還本金（降低月付金）';

  /// A loan with no count of its own (D144): what the page asks.
  static const askPeriods = '填已繳期數會更準';
  static const payments = '還款紀錄';
  static const pay = '記一筆還款';
  static String payment(String day) => '還款 $day';
  static String from(String account) => '從 $account';
}

/// The words of where a sum paid for someone stands (rule B7: written
/// only here and in the app's status words).
abstract final class AdvanceWords {
  static const open = '未收回';
  static const partlySettled = '部分收回';
  static const settled = '已結清';
}

/// [LoanRepay] as the form and a loan's page name it.
String repayName(LoanRepay repay) => switch (repay) {
  LoanRepay.even => '本息平均',
  LoanRepay.principal => '本金平均',
  LoanRepay.interest => '只繳息',
};

/// [LoanPrepay] as the composer asks it and a loan's page says it (D145).
String prepayName(LoanPrepay kind) => switch (kind) {
  LoanPrepay.shorten => '縮短年限',
  LoanPrepay.lower => '降低月付金',
};
