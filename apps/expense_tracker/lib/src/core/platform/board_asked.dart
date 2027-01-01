import 'package:core/foundation_values.dart' show BusinessDate;

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import '../formatting/json_fields.dart';
import '../ledger/persistence/market_sync.dart' show BoardAnswers;
import 'saved_state.dart';

/// The part of [BoardAsked] to follow.
enum BoardAskedTopic {
  /// The stocks asked for, and the session.
  asked,
}

/// The stocks the quote board has answered for since the last session
/// ended, kept on this phone, so a start of the app does not ask for them
/// again; sealed, as the codes say what the book holds; not in the book.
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

  BusinessDate? _session;
  var _stocks = <String>{};

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {}

  @override
  bool readPrivate(JsonFields json) {
    final session = json.text('boardSession');
    final stocks = json.texts('boardStocks');
    if (session == null) return stocks != null;
    try {
      _session = BusinessDate.parse(session);
      _stocks = {...?stocks};
    } on FormatException catch (error, stack) {
      // Written by this class: another text costs one more request.
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
    }
    return true;
  }

  @override
  Map<String, Object?> get plainFields => const {};

  @override
  Map<String, Object?> get privateFields => {
    'boardSession': ?_session?.toString(),
    'boardStocks': _stocks.toList(),
  };

  @override
  bool get noPrivate => _session == null;

  @override
  List<Object?> of(BoardAskedTopic topic) => switch (topic) {
    BoardAskedTopic.asked => [_session, ..._stocks],
  };

  @override
  bool has(String code, BusinessDate session) =>
      _session == session && _stocks.contains(code);

  @override
  void answered(Iterable<String> codes, BusinessDate session) {
    if (codes.isEmpty) return;
    change(() {
      _stocks = {if (_session == session) ..._stocks, ...codes};
      _session = session;
    });
  }
}
