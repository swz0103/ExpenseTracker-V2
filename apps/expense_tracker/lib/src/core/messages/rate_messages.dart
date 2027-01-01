import 'package:design/words/words.dart';

/// What is said of the rates' download (rule B9); the pages' own words
/// are the rates module's.
abstract final class RateMessages {
  /// The download's name, in the diagnostics.
  static const job = Words.rates;

  /// A currency's year, in the diagnostics.
  static const year = '匯率走勢';

  /// The rates of the moment, in the diagnostics; and when only they could
  /// not be had: the foot says whose rates stand in.
  static const now = '即時匯率';
  static const notNow = '現在讀不到$now';

  /// The sites could not be reached, and those kept stand.
  static const kept = '沒有連上，這是上次的匯率';
}
