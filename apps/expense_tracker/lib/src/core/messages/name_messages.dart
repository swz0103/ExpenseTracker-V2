import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/words/words.dart';

/// The words asked before a category, merchant or tag is merged into
/// another or taken off its entries.
abstract final class NameWords {
  static const merge = '合併';
  static String mergeAsk(String from, String into) => '把「$from」合併到「$into」？';

  static String deleteAsk(String name) => '刪除「$name」？';
  static const deleteBody = '紀錄會留著，只拿掉這個名稱';

  /// What it reaches, one line each: 紀錄 43 筆.
  static const records = Words.records;
  static const recurring = Words.recurring;
  static String many(int count) => countOf(count, CountUnit.entries);
}
