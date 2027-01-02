import 'package:core/percent/percent.dart' show rateText;

import '../ledger/ledger.dart';

import 'package:design/display/amount.dart';
import 'package:design/words/words.dart';

/// What a loan's form says when its rate as typed is no number, rather
/// than keep it as no rate.
const loanRateUnreadable = '利率要填數字，例如 2.15';

/// What a loan's form says when its rate is above nothing but less than
/// the least kept, 0.01%: it would be kept as no interest.
const loanRateTooSmall = '利率最小是 0.01%';

/// Why an account's kind cannot change once it has records: said
/// under its kinds, and when a change is refused.
const kindChangeInUseWords = '已有紀錄的帳戶不能改類型';

/// Under the days of the month a card closes or is paid on: a day a
/// month does not have is its last day, and the due day keeps its
/// distance from the close.
const lateMonthDayHint = '選 29–31 日時，沒有這一天的月份以當月最後一天計';

/// What is asked before an account nothing names starts over as the
/// kind called [label]: the title, the yes and the words under it.
(String, String, String) kindChangeQuestion(String label) =>
    ('改成「$label」？', '改類型', '目前餘額、信用額度和結帳日會重設，請重新填寫');

/// Why a form put aside cannot be kept under the category [name], since
/// merged away or removed.
String categoryGoneWords(String name) => '分類「$name」已不在，請重新選擇';

/// Why a form put aside cannot pay for a person since archived or
/// removed.
const personGoneWords = '代墊的對象已封存或刪除，請重新選擇';

/// Why a tag picked or typed is not put on an entry that already holds
/// the [most] it may.
String tooManyTagsWords(int most) => '一筆最多 $most 個標籤';

/// Asked before a new cash, bank or payment account is kept below zero:
/// more often a slip of the keys than an overdraft.
const negativeOpeningWords = '期初餘額是負數，確定要儲存嗎？';

/// Asked before a new card is kept owing more than its limit.
const overLimitWords = '期初欠款超過信用額度，確定要儲存嗎？';

/// The title of the editor of a new category: of income, or of
/// spending.
String newCategoryTitle({required bool income}) => income ? '新增收入分類' : '新增支出分類';

/// Why a category is not kept without a name: 儲存 says so rather than
/// doing nothing.
const blankCategoryNameWords = '請輸入分類名稱';

/// Why a category cannot be named [name]: the book keeps it for itself,
/// a # being a tag's mark.
String reservedCategoryWords(String name) =>
    name.startsWith('#') ? '分類名稱不能以 # 開頭，# 是標籤的記號' : '「$name」是帳本保留的名稱，請換一個';

/// Why an account's kind changed without the fresh start it needs is not
/// saved: picked again from 類型, it is asked first.
const kindNotAgreedWords = '改類型會重設餘額，請從「類型」重新選擇';

/// What the person is told when the ledger will not keep a record, or
/// warns before keeping it: every reason's words, in one place. What the
/// book holds (a balance, shares, what of a purchase is left to refund)
/// is told in its [figures] only where the caller knows amounts are not
/// hidden; without, the same is said with none. What was typed itself
/// (the parts of a split) is told either way.
String validationMessage(RecordIssue issue, {bool figures = false}) =>
    switch (issue) {
      MissingAmount(trade: true) => '請輸入股數和成交價',
      MissingAmount() => '請輸入金額',
      // Exception to glossary: 記錄 is the verb here.
      AmountTooLarge() => '金額超過可記錄的上限',
      NegativeCharge() => '手續費和稅不能是負數',
      DateNotMidnight() => '日期無效，請重新選擇',
      UnknownAccount() => '找不到這個帳戶，請重新選擇',
      MissingDestination() => '請選擇轉入帳戶',
      SameAccountTransfer() => '轉出與轉入不能是同一個帳戶',
      MissingHomeAmount() => '還沒有匯率，請輸入${Words.homeWorth}的金額',
      CardTransferOut() => '信用卡不能轉出，請記成支出',
      ForeignTransferFee() => '外幣帳戶轉出時不能記手續費',
      CardPaymentFee() => '繳卡費不記手續費，請另記一筆支出',
      MissingReceivedAmount() => '還沒有匯率，請輸入轉入金額',
      ForeignCardPayment() => '外幣帳戶不能直接繳卡費',
      ForeignInvestment() => '投資請用新台幣帳戶',
      InvestmentFromDebt() => '買賣股票要用現金或銀行帳戶付款',
      ReductionExceedsHolding(:final held) =>
        '減少的股數超過持股${figures ? '（${groupDigits(held)} 股）' : ''}',
      TaxExceedsDividend() => '補充保費不能超過股息',
      MissingHolding() => '請選擇投資標的',
      MissingShares() => '請輸入股數',
      // Exception to glossary: 記錄 is the verb here.
      SharesTooLarge() => '股數超過可記錄的上限',
      DayTradeNotSale() => '只有賣出可以是當日沖銷',
      DateTooFarAhead(:final days) => '日期最多只能排到 $days 天後',
      InvestmentPlanned() => '股票買賣與股息要在當天或之前記，不能預定',
      SaleExceedsHolding(later: false) => '賣出股數超過持股',
      SaleExceedsHolding(later: true) => '這樣之後的賣出或減資會超過持股，請先改那一筆',
      RefundToOtherAccount() => '信用卡消費的退款要退回同一張卡',
      RefundOtherCurrency() => '退款要退回和原支出同一種幣別的帳戶',
      EntryDeleted() => '這筆已刪除，可到「最近刪除」救回',
      RefundedPurchaseGone() => '這筆消費有退款，不能整筆改掉；請先刪除它的退款',
      RefundExceedsRemaining(:final left, :final currency) =>
        '超過可退金額${figures ? ' ${amountIn(left, currency)}' : ''}',
      RefundedBeyondAmount() => '這筆已有退款，金額不能少於已退的金額',
      RefundedBeyondPart(:final category) => '這筆已有退款，「$category」的金額不能少於已退的金額',
      RefundedOtherCurrency() => '這筆已有退款，不能改成其他幣別的帳戶',
      RefundedBeforeSpending() => '這筆已有退款，日期不能晚於退款的日期',
      RefundBeforeSpending() => '退款的日期不能早於原支出的日期',
      SplitPartNotPositive() => '拆分的每一項金額都要大於 0',
      SplitTotalMismatch(:final difference) =>
        '拆分的金額要等於總額（差 ${groupDigits(difference)}）',
      InstallmentsOffCard() => '只有信用卡消費可以分期',
      InstallmentsOutOfRange(:final max) => '分期最多 $max 期',
      NegativeBalanceAfter(:final after) =>
        '扣款後餘額為負${figures ? '（${groupDigits(after)}）' : ''}',
      IntervalTooSmall() => '重複的間隔至少要 1',
      DayOutOfRange() => '日期要在 1 到 31 日之間',
      EndsBeforeStart() => '結束日不能早於開始日',
      BlankName() => '請輸入帳戶名稱',
      ClosingDayOutOfRange() => '結帳日要在 1 到 31 日之間',
      DueDayOutOfRange() => '繳款日要在 1 到 31 日之間',
      NegativeCreditLimit() => '信用額度不能是負數',
      NegativeLoanRate() => '利率不能是負數',
      LoanRateTooHigh(:final max) => '利率不能超過 ${rateText(max)}%，請確認是否打錯',
      KindChangeInUse() => kindChangeInUseWords,
      ArchivedOwing() => '還有沒結清的款項，結清後才能封存',
      CloseMoveRefused() => '結帳日只能前後調 7 天，且要在前後兩期之間、繳款日之前',
      NegativeBudgetLimit() => '預算額度不能是負數',
      WarningOutOfRange() => '提醒比例要在 1% 到 100% 之間',
      BlankGoalName() => '請輸入目標名稱',
      MissingGoalTarget() => '請輸入目標金額',
      GoalDueBeforeStart() => '期限不能早於開始存的月份',
      GoalOverdrawn() => '拿出來的錢不能超過目標裡存的',
    };

/// The words of a loan's 開始日 on its form.
abstract final class LoanFormWords {
  /// Its picker's title.
  static const start = '開始日';

  /// The block's label: which day it is.
  static const startLabel = '開始日 · 第一期還款日';

  /// The block while no day is chosen: the first payment starts it.
  static const startUnset = '照第一筆還款';

  /// A day after the first payment into the loan: that payment would be
  /// counted as one made early, and every period after it shifts.
  static const startAfterFirstPaid = '開始日不能晚於第一筆還款日';

  /// The loan's own count of periods paid, and the same typed as
  /// the periods left instead: the panel's title, its two ways, and the
  /// block's label for each.
  static const periods = '目前已繳幾期';
  static const paidWay = '填已繳';
  static const leftWay = '填剩餘';
  static const periodsPaid = '已繳期數';
  static const periodsLeft = '剩餘期數';

  /// The count while none is given: worked out from the payments.
  static String periodsUnset(int inferred) => '推算 $inferred 期';

  /// A count that is no whole number from nothing to the loan's months.
  static const periodsBad = '期數要是 0 到總期數之間的整數';

  /// A repayment's period, on the composer.
  static const period = '第幾期';
  static String periodOf(int period) => '第 $period 期';

  /// A repayment beyond the periods it pays: the composer's
  /// question, and what it says until it is answered.
  static const prepay = '提前還款';
  static const prepayAsk = '提前還款：請選縮短年限、降低月付金或一般還款';

  /// The answer that is neither: a repayment as any other,
  /// the loan's terms untouched.
  static const plainRepay = '一般還款';
}

/// The words of an account's 期初餘額 on its form.
abstract final class OpeningWords {
  /// The field's title on an account of money.
  static const title = '期初餘額';

  /// The field's title on a card or loan: what was owed at the start.
  static const debtTitle = Words.owedFromStart;

  /// The title on an account that is a [debt] or not.
  static String of({required bool debt}) => debt ? debtTitle : title;

  /// Under the field: what changing it does, apart from 目前餘額.
  static const detail = '開始記帳前就有的錢，改了目前餘額也會變';

  /// Under the field when the book has records older than the account's
  /// first: one written back to then changes 目前餘額 unless the opening
  /// is changed with it.
  static const backdated = '補記更早的紀錄會改變餘額，記得一起調整';

  /// Both changed at once: each is worked out from the other, so one at
  /// a time.
  static const bothChanged = '期初餘額和目前餘額請分開修改，一次改一個';
}

/// 代墊 chosen with no one to lend to yet.
const lendToWhomWords = '請選擇代墊對象';

/// A share lent of nothing, or less.
const lentNotPositiveWords = '代墊的金額要大於 0';

/// Shares lent past the whole amount, by [over], written.
String lentOverTotalWords(String over) => '代墊的金額超過總額（多 $over）';
