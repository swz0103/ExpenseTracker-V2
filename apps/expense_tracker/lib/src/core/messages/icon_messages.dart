import 'package:design/words/words.dart';

/// The words of 選圖示, where a category or an account takes its mark.
abstract final class IconWords {
  static const title = '選圖示';

  /// The pill that shows every group.
  static const all = Words.all;

  /// The magnifier, and what its box asks for.
  static const search = '找圖示';
  static const hint = '名稱，例如咖啡';

  static String notFound(String typed) => '沒有叫「$typed」的圖示';

  /// What a screen reader calls a mark to choose.
  static String mark(String name) => '圖示：$name';
}
