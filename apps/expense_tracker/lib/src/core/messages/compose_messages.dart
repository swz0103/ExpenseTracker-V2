import 'package:design/words/words.dart';

/// What 記一筆's main button, or its keypad's ✓, says: what is about to
/// be recorded.
abstract final class SaveWords {
  static const edit = '儲存修改';
  static const refund = '記下${Words.refund}';
  static const lend = '記下代墊';
  static const repay = '記下還款';
  static const expense = '記下支出';
  static const income = '記下收入';
  static const transfer = '記下轉帳';
  static const buy = '記下買進';
  static const sell = '記下賣出';
  static const dividend = '記下股息';
}

/// Sharing one amount out among several categories.
abstract final class SplitWords {
  static const drop = '不分到這類';
}

/// A transfer's two ends, as its cards and the accounts under the form
/// call them.
abstract final class EndWords {
  static const from = '轉出帳戶';
  static const to = '轉入帳戶';
}

/// A tab with a form put aside, as a screen reader says it, and what is
/// said as one is.
const draftKeptWords = '有暫存';
String draftKeptNote(List<String> tabs) =>
    '已暫存在${[for (final tab in tabs) '「$tab」'].join()}';

/// After 全部清掉, beside 復原.
const clearedWords = '已全部清掉';

/// On the card of a sum someone still owes.
abstract final class OwedWords {
  /// When it was lent, as [day], for one of several paid together.
  static String together(String day) => '$day 一起付的';
}
