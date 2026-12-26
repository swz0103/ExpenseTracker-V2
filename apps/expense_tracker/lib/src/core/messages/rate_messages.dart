import 'package:design/words/words.dart';

/// What is said of the rates' download (rule B9); the pages' own words
/// are the rates module's.
abstract final class RateMessages {
  /// The download's name, in the diagnostics.
  static const job = Words.rates;

  /// A currency's year, in the diagnostics.
  static const year = '匯率走勢';

  /// The site could not be reached, and those kept stand.
  static const kept = '沒有連上，這是上次的匯率';
}
