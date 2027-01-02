import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/words/words.dart';

import '../ledger/review/old_shapes.dart';
import '../ledger/ledger.dart';

/// The words of 待檢查紀錄, in one place: what each old shape is,
/// in plain words, and what the person does about it.
abstract final class ReviewMessages {
  static const title = '待檢查紀錄';

  /// Under the title: what the page is, and that nothing changed yet.
  static const intro = '舊版留下、內容不完整的紀錄，點一筆就能修改';

  /// When nothing is left to look at.
  static const none = '沒有需要檢查的紀錄';

  static const toFixHead = '需要你修正';
  static const autoFixedHead = '已自動補上，請確認';

  /// Under [autoFixedHead].
  static const autoFixedIntro = '依當天匯率補上，有誤可點開修改';

  /// What 更多 says of the page while it lists any.
  static String moreDetail(int count) =>
      '${countOf(count, CountUnit.entries)}舊紀錄需要你看一下';

  /// What 更多 says of the page while nothing in it counts but
  /// records put right by themselves are yet to be checked.
  static String moreToCheck(int count) =>
      '${countOf(count, CountUnit.entries)}自動補上的紀錄請確認';

  /// What 更多 says of the page once the person said 看過了 of all it
  /// lists: they stay listed, to open again.
  static const moreAllSeen = '都已看過';

  /// The button that marks a record, or the records put right by
  /// themselves, looked at: shown muted, and no longer counted.
  static const seen = '看過了';

  /// The count beside the page's name in 更多.
  static String countPill(int count) => countOf(count, CountUnit.entries);

  /// What is wrong with a record of [shape], in one plain sentence.
  static String problemOf(OldShape shape) => switch (shape) {
    OldShape.foreignWithoutHome => '沒有新台幣金額，外幣數字被當成新台幣',
    OldShape.crossCurrencyWithoutReceived => '沒填收到多少，目前當成相同的數字',
    OldShape.incomeUnderSpendingCategory => '這筆收入放在支出分類下',
    OldShape.spendingUnderIncomeCategory => '這筆支出放在收入分類下',
    OldShape.foreignTransferFee => '外幣手續費被當成新台幣',
    OldShape.oversoldTrade => '賣出的股數比持有的多，沒有算進持股',
    OldShape.tradeWithoutStock => '沒有選股票，沒有算進持股',
    OldShape.foreignTrade => '用外幣帳戶付款，目前以相同數字扣款',
    OldShape.missingAccount => '這筆紀錄的帳戶已經不在帳本裡',
    OldShape.instalmentsOffCard => '分期付款記在不是信用卡的帳戶上',
  };

  /// What the person does about a record of [shape].
  static String actionOf(OldShape shape) => switch (shape) {
    OldShape.foreignWithoutHome => '填入折合新台幣的金額',
    OldShape.crossCurrencyWithoutReceived => '填入轉入帳戶收到的金額',
    OldShape.incomeUnderSpendingCategory => '改選收入分類，或改記成退款',
    OldShape.spendingUnderIncomeCategory => '改選支出分類',
    OldShape.foreignTransferFee => '刪除手續費，另記一筆支出',
    OldShape.oversoldTrade => '改正股數，或先補記之前的買進',
    OldShape.tradeWithoutStock => '選擇股票',
    OldShape.foreignTrade => '改用新台幣帳戶付款',
    OldShape.missingAccount => '選擇帳戶',
    OldShape.instalmentsOffCard => '改到信用卡，或改成一次付清',
  };

  /// A record kept in the archived 找不到的帳戶.
  /// The same whether or not the fix kept the account it named
  /// (`AutoFix.from`): an id means nothing to the person.
  static const movedProblem = '原本的帳戶不在了，先收進「$missingAccountName」';
  static const movedAction = '移到其他帳戶';

  /// A name records are under that no category has ([LooseCategory]).
  static String looseTitle(LooseCategory c) =>
      '${c.income ? Words.income : Words.expense}分類「${c.name}」';
  static const looseProblem = '這個分類已經不在帳本裡';
  static const looseAction = '新增同名的分類接回';

  /// What of the book is under it: 用在 3 筆紀錄、1 筆手續費、預算.
  static String looseUses(LooseCategory c) =>
      '用在 ${[if (c.entries > 0) '${countOf(c.entries, CountUnit.entries)}紀錄', if (c.fees > 0) '${countOf(c.fees, CountUnit.entries)}手續費', if (c.recurring > 0) '${countOf(c.recurring, CountUnit.entries)}定期交易', if (c.budget) '預算', if (c.subcategories > 0) '${countOf(c.subcategories, CountUnit.pieces)}子分類'].join('、')}';

  /// What the book step did, for [AutoFixKind] other than moved.
  static String autoFixedOf(AutoFixKind kind) => switch (kind) {
    AutoFixKind.home => '已依當天匯率補上新台幣金額',
    AutoFixKind.received => '已依當天匯率補上轉入帳戶收到的金額',
    AutoFixKind.fee => '手續費已依當天匯率另記成一筆支出',
    AutoFixKind.moved => movedProblem,
  };

  /// What 記一筆 says below the form of a record opened from the list:
  /// what is wrong, then what to do.
  static String formNote(String problem, String action) => '$problem。$action。';

  /// What the person does with a record put right by itself.
  static const autoFixedAction = '請確認金額';
}
