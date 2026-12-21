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
