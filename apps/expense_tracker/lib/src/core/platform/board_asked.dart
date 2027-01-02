import 'package:core/foundation_values.dart' show BusinessDate;

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import '../formatting/json_fields.dart';
import '../ledger/persistence/market_sync.dart' show BoardAnswer, BoardAnswers;
import 'saved_state.dart';

/// The part of [BoardAsked] to follow.
enum BoardAskedTopic {
  /// The stocks asked for, and the session.
  asked,
}

/// The quote board's answers since the last session ended, kept on this
/// phone, so a start of the app does not ask for the same stocks again;
/// sealed, as the codes say what the book holds; not in the book.
final class BoardAsked extends SavedState<BoardAskedTopic>
    implements BoardAnswers {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  BoardAsked() : super(BoardAskedTopic.values);

  static const savedAs = StatePart(
    'quote-board',
    keys: [],
    privateKeys: ['boardSession', 'boardStocks'],
  );

  // What a stock's answer is kept as, under its code in `boardStocks`.
  static const _left = 'left';
  static const _at = 'at';

  BusinessDate? _session;
  var _stocks = <String, BoardAnswer>{};

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {}

  @override
  bool readPrivate(JsonFields json) {
    final session = json.text('boardSession');
    final stocks = json.object('boardStocks');
    if (session == null) return stocks != null;
    try {
      _session = BusinessDate.parse(session);
      _stocks = {
        if (stocks != null)
          for (final code in stocks.json.keys) code: ?_answer(stocks, code),
      };
    } on FormatException catch (error, stack) {
      // Written by this class: another text costs a few more requests.
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
    }
    return true;
  }

  /// The answer kept for [code]; null for none that can be read, and the
  /// stock is asked for as if it never was.
  static BoardAnswer? _answer(JsonFields stocks, String code) {
    final kept = stocks.object(code);
    final left = kept?.whole(_left);
    final at = DateTime.tryParse(kept?.text(_at) ?? '');
    return left == null || at == null ? null : (left: left, at: at);
  }

  @override
  Map<String, Object?> get plainFields => const {};

  @override
  Map<String, Object?> get privateFields => {
    'boardSession': ?_session?.toString(),
    'boardStocks': {
      for (final MapEntry(key: code, value: answer) in _stocks.entries)
        code: {_left: answer.left, _at: answer.at.toUtc().toIso8601String()},
    },
  };

  @override
  bool get noPrivate => _session == null;

  @override
  List<Object?> of(BoardAskedTopic topic) => switch (topic) {
    BoardAskedTopic.asked => [_session, ..._stocks.keys, ..._stocks.values],
  };

  @override
  BoardAnswer? answerOf(String code, BusinessDate session) =>
      _session == session ? _stocks[code] : null;

  @override
  void answered(Map<String, BoardAnswer> answers, BusinessDate session) {
    if (answers.isEmpty) return;
    change(() {
      _stocks = {if (_session == session) ..._stocks, ...answers};
      _session = session;
    });
  }
}
