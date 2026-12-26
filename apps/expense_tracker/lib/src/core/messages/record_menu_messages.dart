import 'package:design/display/amount.dart';

/// The words of the quick menu a long press on a record opens (H2), and
/// of the bar over records picked.
abstract final class RecordMenuWords {
  static const changeCategory = '改分類';
  static const changeAccount = '改帳戶';
  static const noAccountFits = '沒有帳戶能放這些紀錄';
  static const changeDate = '改日期';
  static const makeLend = '變成代墊';
  static const pickMany = '多選';

  /// Over the records picked: how many, and that a tap adds or drops one.
  static String picked(int count) =>
      '已選 ${countOf(count, CountUnit.entries)} · 點紀錄可加選或取消';
}
