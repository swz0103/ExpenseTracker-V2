import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart' show AmountProblem;
import 'package:flutter/foundation.dart' show compute;
import 'package:ledger_import_export/calc/import_file.dart'
    show CsvRead, Import, readCsvText, sliceDueOn;
import 'package:ledger_import_export/model/import_book.dart';
import 'package:ledger_import_export/model/import_reads.dart'
    as reads
    show addImport;
import 'package:ledger_import_export/model/import_reads.dart' hide addImport;

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/services/entry_validator.dart' show TradeRun;
import '../../../core/messages/amount_messages.dart' show amountProblemMessage;
import '../../../core/messages/validation_messages.dart';

/// What an import reads of a book ([ImportBook]), from the ledger's own
/// readers, services and rules: one source for each answer. Given the
/// parts it reads (docs/adr/0013-models-take-what-they-use.md); the
/// entries lately deleted (`trashed`) are walked once, as it is made.
final class LedgerImports implements ImportBook {
  LedgerImports({
    required this.accountReader,
    required this.categoryReader,
    required this.entryReader,
    required this.queries,
    required this.validator,
    required this.marketData,
    required this.recurring,
    required Iterable<Entry> trashed,
    required this.today,
    required this._newId,
  }) {
    for (final e in trashed) {
      _trashed.add(e.id);
      if (e.group case final group?) _trashedGroups.add(group);
    }
  }

  final AccountReader accountReader;
  final CategoryReader categoryReader;
  final EntryReader entryReader;
  final EntryQueryService queries;
  final EntryValidator validator;
  final MarketDataReader marketData;
  final RecurringReader recurring;
  final String Function() _newId;
  final _trashed = <String>{};
  final _trashedGroups = <String>{};

  @override
  final DateTime today;

  @override
  String newId() => _newId();

  @override
  List<Account> get accounts => accountReader.all;

  @override
  Account account(String id) => accountReader.resolve(id);

  @override
  bool holdsAccount(String id) => accountReader.contains(id);

  @override
  List<Category> get categories => categoryReader.all;

  @override
  Category categoryNamed(String name) => categoryReader.byName(name);

  @override
  bool isCategoryNameFree(String name) => categoryReader.isNameFree(name);

  @override
  List<Category> categoriesFor({required bool income}) =>
      categoryReader.forEntries(income: income);

  @override
  Entry? entry(String id) => entryReader.byId(id);

  @override
  List<Entry> get entries =>
      // Exception to as-of-today: an import looks for any day's entry.
      entryReader.all;

  @override
  List<Entry> inGroup(String group) =>
      // Exception to as-of-today: a group of any day is one not to join.
      entryReader.inGroup(group);

  @override
  List<Entry> inMonth(int year, int month) =>
      // Exception to as-of-today: a line the book holds, 預定 or not.
      entryReader.inMonth(year, month);

  @override
  List<Entry> refundsOf(String id) => entryReader.refundsOf(id);

  @override
  int refundable(Entry original) => queries.refundable(original);

  @override
  Entry? lastAt(String shop) => queries.lastAt(shop);

  @override
  String? categoryAt(String shop) => queries.categoryAt(shop);

  @override
  RecordIssue? validate(
    Entry entry, {
    required bool holdings,
    Iterable<Account> opening = const [],
    ({Entry original, int left})? refunding,
  }) => validator.validate(
    entry,
    holdings: holdings,
    opening: opening,
    refunding: refunding,
  );

  @override
  TradeCheck tradeRun() => _Trades(validator.tradeRun());

  @override
  FoundOn? rateFoundOn(String currency, DateTime day) =>
      marketData.rateOn(currency, day)?.found;

  @override
  int? toHomeOn(int amount, String currency, DateTime day) =>
      marketData.toHomeOn(amount, currency, day);

  @override
  bool holdsRecurring(String id) => recurring.byId(id) != null;

  @override
  bool inTrash(String id) => _trashed.contains(id);

  @override
  bool groupInTrash(String group) => _trashedGroups.contains(group);

  @override
  String explain(RecordIssue issue) => validationMessage(issue);

  @override
  String amountProblem(AmountProblem problem) => amountProblemMessage(problem);
}

/// The ledger's run of trades, as an import checks them.
final class _Trades implements TradeCheck {
  _Trades(this._run);

  final TradeRun _run;

  @override
  bool holds(Entry entry) => _run.holds(entry);

  @override
  void add(Entry entry) => _run.add(entry);
}

/// What an import reads of [ledger] ([LedgerImports]): its readers,
/// services and rules, and the entries lately deleted.
LedgerImports importBookOf(Ledger ledger) => LedgerImports(
  accountReader: ledger.accounts,
  categoryReader: ledger.categories,
  entryReader: ledger.entries,
  queries: ledger.entryQueryService,
  validator: ledger.entryValidator,
  marketData: ledger.marketData,
  recurring: ledger.recurring,
  trashed: [for (final t in ledger.trash.all) t.entry],
  today: ledger.today,
  newId: ledger.newId,
);

/// What 匯入與匯出 reads and changes of [ledger] ([ImportReads]): an
/// import's reads made anew for each read ([importBookOf]), the open
/// accounts, the one change through the entries' commands, and [files]
/// (the backup manager's, when the phone has one: modules.dart).
final class LedgerImportReads extends LedgerImportWrites
    implements ImportReads {
  LedgerImportReads(this.ledger, {this.files}) : super(ledger.entryCommands);

  final Ledger ledger;

  @override
  final ImportFiles? files;

  @override
  ImportBook importBook() => importBookOf(ledger);

  @override
  List<Account> get openAccounts => ledger.accounts.open;
}

/// The entries' [commands] as an import adds to them ([ImportWrites]).
class LedgerImportWrites implements ImportWrites {
  LedgerImportWrites(this.commands);

  final EntryCommands commands;

  @override
  Undo addAll(
    List<Entry> entries, {
    List<Account> accounts = const [],
    List<Category> categories = const [],
  }) => commands.addAll(entries, accounts: accounts, categories: categories);
}

/// Adds what [found] holds with [commands] (the module's `addImport`), its
/// new accounts and categories with its entries, as one change; the
/// [Undo] takes it back (D82).
Undo addImport(EntryCommands commands, Import found) =>
    reads.addImport(LedgerImportWrites(commands), found);

/// [readCsvText] on a worker isolate, as the import page reads a long
/// file (`importCsvApart`'s `apart`).
Future<CsvRead> readApart(String text) => compute(readCsvText, text);

/// Whether a slice of reading is spent, for `importCsvApart`'s `due`, on
/// a stopwatch started now (`sliceDueOn`, review 79 #1).
bool Function() sliceDue() {
  final watch = Stopwatch()..start();
  return sliceDueOn(() => watch.elapsed);
}
