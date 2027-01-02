import 'package:core/foundation_values.dart' show BusinessDate;

/// The quote board's last answer for a stock since a session ended: when
/// it came (`at`) and how many more times the board may be asked for the
/// session's close (`left`), none once it had it.
typedef BoardAnswer = ({int left, DateTime at});

/// Remembers the quote board's answers since a session ended, so a stock is
/// not asked for at every look (`MarketSync.boardAsks`).
abstract interface class BoardAnswers {
  /// The board's last answer for [code] since [session] ended; null when it
  /// has given none.
  BoardAnswer? answerOf(String code, BusinessDate session);

  /// Keeps [answers], by code, as the last ones since [session] ended;
  /// those of an earlier session are let go of.
  void answered(Map<String, BoardAnswer> answers, BusinessDate session);
}
