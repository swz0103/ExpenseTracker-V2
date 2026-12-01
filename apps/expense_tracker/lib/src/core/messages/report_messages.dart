import 'package:design/words/words.dart';

/// What the report's 分類 tab says around its blocks.
abstract final class ReportText {
  /// Over the blocks: the category that spent the most, and its [share]
  /// of what the blocks spent.
  static String biggest(String name, String share) => '最大分類 $name $share';

  /// Under the blocks: a category whose refunds of earlier purchases came
  /// to more than the period spent on it, and by how much ([amount],
  /// signed).
  static String refunded(String name, String amount) =>
      '$name ${Words.refund} $amount';
}
