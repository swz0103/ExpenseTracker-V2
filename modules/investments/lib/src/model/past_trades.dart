import 'dart:typed_data';

import 'package:ledger_entries/model.dart' show Entry;

import '../calc/statement.dart' show Statement;
import '../calc/stock_names.dart' show StockNames;

/// 過往投資: the trades from before the book was kept, which count towards
/// what is held and net worth but are no record of an account, and so move
/// no balance, 收支 or month. The app answers it over its ledger.
abstract interface class PastTrades {
  /// Every past trade the person wrote, newest first; the splits kept
  /// beside them are not among them.
  List<Entry> get written;

  /// The splits kept beside the past trades of [code], oldest first.
  List<Entry> splitsOf(String code);

  /// The past shares of [code] still held, in today's shares.
  int sharesOf(String code);

  /// An id for a new trade, never used before.
  String newId();

  /// The day shares of [code] bought on a day not remembered are dated on.
  DateTime undatedDayOf(String code);

  /// Keeps [trades] in place of those of the ids [replacing], with the
  /// splits they have been through, as one change; what takes it back. A
  /// sale of more than was held is refused, as any trade's.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function() keep(List<Entry> trades, {Iterable<String> replacing});

  /// The stocks the exchanges list, and those the book holds; only the
  /// book's while they cannot be reached.
  Future<StockNames> stocks();

  /// Whether statements can be chosen here: not in the preview.
  bool get choosesFiles;

  /// Lets the person choose statements; null when they choose none.
  Future<List<StatementFile>?> chooseFiles();

  /// Reads [files], each a PDF or a CSV, those locked with [password].
  Future<StatementRead> read(List<StatementFile> files, {String? password});
}

/// A file chosen, by its name.
typedef StatementFile = ({String name, Uint8List bytes});

/// What reading statements came to.
sealed class StatementRead {
  const StatementRead();
}

/// The files are statements, and [statement] is all their trades.
final class StatementFound extends StatementRead {
  const StatementFound(this.statement);

  final Statement statement;
}

/// One needs a password, or another than the one given.
final class StatementLocked extends StatementRead {
  const StatementLocked();
}

/// The file called [name] is no statement this app reads, and [why].
final class StatementUnreadable extends StatementRead {
  const StatementUnreadable(this.name, this.why);

  final String name;
  final UnreadableWhy why;
}

/// What kept a file from being read.
enum UnreadableWhy {
  /// No PDF or CSV, or one made or locked in a way this app cannot open.
  file,

  /// Opened, but no words in it can be read: a scan, or letters that do
  /// not say what they stand for.
  noWords,

  /// Its words can be read, but none head trades.
  noTrades,
}
