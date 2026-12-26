import 'package:design/display/amount.dart';

/// The words of the quick menu a long press on a record opens (H2), and
/// of the bar over records picked.
abstract final class RecordMenuWords {
  static const changeCategory = '改分類';
  static const changeAccount = '改帳戶';
  static const whichCategory = '改成哪個分類';
  static const whichAccount = '改到哪個帳戶';
  static const noAccountFits = '沒有帳戶能放這些紀錄';
  static const changeDate = '改日期';
  static const makeLend = '變成代墊';
  static const pickMany = '多選';

  /// What a change did, such as [changeCategory]: to how many of [total],
  /// the others being of no kind it fits.
  static String done(String what, int changed, int total) {
    final reached = '已$what ${countOf(changed, CountUnit.entries)}';
    return changed == total
        ? reached
        : '$reached，其餘 ${countOf(total - changed, CountUnit.entries)}不適用';
  }

  /// Over the records picked: how many, and that a tap adds or drops one.
  static String picked(int count) =>
      '已選 ${countOf(count, CountUnit.entries)} · 點紀錄可加選或取消';
}
