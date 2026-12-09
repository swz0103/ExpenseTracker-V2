import '../ledger/journal/old_shapes.dart';
import '../ledger/ledger.dart';

/// The words of 待檢查紀錄 (D153), in one place: what each old shape is,
/// in plain words, and what the person does about it.
abstract final class ReviewMessages {
  static const title = '待檢查紀錄';

  /// Under the title: what the page is, and that nothing changed yet.
  static const intro = '這些是舊版 App 留下、格式不完整的紀錄。在您修正之前，數字照原本的算法計算。點一筆就能修改。';

  /// When nothing is left to look at.
  static const none = '沒有需要檢查的紀錄';

  static const toFixHead = '需要您修正';
  static const autoFixedHead = '已自動補上，請確認';

  /// Under [autoFixedHead].
  static const autoFixedIntro = '這些已依當天的匯率自動補上，請看一下是否正確；有誤可點開修改';

  /// What 更多 says of the page while it lists any.
  static String moreDetail(int count) => '$count 筆舊紀錄需要您看一下';

  /// What 更多 says of the page while nothing in it counts (D161) but
  /// records put right by themselves are yet to be checked.
  static String moreToCheck(int count) => '$count 筆自動補上的紀錄請確認';

  /// What 更多 says of the page once the person said 看過了 of all it
  /// lists (D161): they stay listed, to open again.
  static const moreAllSeen = '都已看過';

  /// The button that marks a record, or the records put right by
  /// themselves, looked at (D161): shown muted, and no longer counted.
  static const seen = '看過了';

  /// The count beside the page's name in 更多.
  static String countPill(int count) => '$count 筆';

  /// What is wrong with a record of [shape], in one plain sentence.
  static String problemOf(OldShape shape) => switch (shape) {
    OldShape.foreignWithoutHome => '外幣收支沒有新台幣金額，目前把外幣數字直接當成新台幣計算',
    OldShape.crossCurrencyWithoutReceived => '跨幣轉帳沒有填收到多少，目前當成收到相同的數字',
    OldShape.incomeUnderSpendingCategory => '這筆收入放在支出分類下',
    OldShape.spendingUnderIncomeCategory => '這筆支出放在收入分類下',
    OldShape.foreignTransferFee => '外幣帳戶轉出時記了手續費，目前把手續費的外幣數字當成新台幣計算',
    OldShape.oversoldTrade => '賣出的股數比當時持有的多，持股沒有算進這一筆',
    OldShape.tradeWithoutStock => '這筆股票交易沒有選是哪一支股票，持股沒有算進這一筆',
    OldShape.foreignTrade => '股票交易用外幣帳戶付款，目前以相同數字扣外幣帳戶',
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

  /// A record kept in the archived 找不到的帳戶 (JRN-09).
  /// The same whether or not the fix kept the account it named
  /// (`AutoFix.from`): an id means nothing to the person.
  static const movedProblem = '原本的帳戶已不存在，已先收進封存的「$missingAccountName」';
  static const movedAction = '移到其他帳戶';

  /// What the book step did, for [AutoFixKind] other than moved.
  static String autoFixedOf(AutoFixKind kind) => switch (kind) {
    AutoFixKind.home => '已依當天匯率補上新台幣金額',
    AutoFixKind.received => '已依當天匯率補上轉入帳戶收到的金額',
    AutoFixKind.fee => '外幣手續費已依當天匯率另記成一筆支出，轉帳不再記手續費',
    AutoFixKind.moved => movedProblem,
  };

  /// What 記一筆 says below the form of a record opened from the list:
  /// what is wrong, then what to do.
  static String formNote(String problem, String action) => '$problem。$action。';

  /// What the person does with a record put right by itself.
  static const autoFixedAction = '請確認金額';
}
