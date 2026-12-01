import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart' show AmountProblem;
import 'package:flutter/foundation.dart' show compute;
import 'package:ledger_import_export/calc/import_file.dart'
    show CsvRead, Import, importSlice, readCsvText;
import 'package:ledger_import_export/model/import_book.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/services/entry_validator.dart' show TradeRun;
import '../../../core/messages/amount_messages.dart' show amountProblemMessage;
import '../../../core/messages/validation_messages.dart';

/// What an import reads of [ledger] ([ImportBook]), from the ledger's own
/// readers and rules: one source for each answer. The trash is walked
/// once, as the reads are made.
final class LedgerImports implements ImportBook {
  LedgerImports(this.ledger) {
    for (final t in ledger.trash.all) {
      _trashed.add(t.entry.id);
      if (t.entry.group case final group?) _trashedGroups.add(group);
    }
  }

  final Ledger ledger;
  final _trashed = <String>{};
  final _trashedGroups = <String>{};

  @override
  late final DateTime today = ledger.today;

  @override
  String newId() => ledger.newId();

  @override
  List<Account> get accounts => ledger.accounts.all;

  @override
  Account account(String id) => ledger.accounts.resolve(id);

  @override
  bool holdsAccount(String id) => ledger.accounts.contains(id);

  @override
  List<Category> get categories => ledger.categories.all;

  @override
  Category categoryNamed(String name) => ledger.categories.byName(name);

  @override
  bool isCategoryNameFree(String name) => ledger.categories.isNameFree(name);

  @override
  List<Category> categoriesFor({required bool income}) =>
      ledger.categories.forEntries(income: income);

  @override
  Entry? entry(String id) => ledger.entries.byId(id);

  @override
  List<Entry> get entries =>
      // Exception to as-of-today: an import looks for any day's entry.
      ledger.entries.all;

  @override
  List<Entry> inGroup(String group) =>
      // Exception to as-of-today: a group of any day is one not to join.
      ledger.entries.inGroup(group);

  @override
  List<Entry> inMonth(int year, int month) =>
      // Exception to as-of-today: a line the book holds, 預定 or not.
      ledger.entries.inMonth(year, month);

  @override
  List<Entry> refundsOf(String id) => ledger.entries.refundsOf(id);

  @override
  int refundable(Entry original) =>
      ledger.entryQueryService.refundable(original);

  @override
  Entry? lastAt(String shop) => ledger.entryQueryService.lastAt(shop);

  @override
  String? categoryAt(String shop) => ledger.entryQueryService.categoryAt(shop);

  @override
  RecordIssue? validate(
    Entry entry, {
    required bool holdings,
    Iterable<Account> opening = const [],
    ({Entry original, int left})? refunding,
  }) => ledger.entryValidator.validate(
    entry,
    holdings: holdings,
    opening: opening,
    refunding: refunding,
  );

  @override
  TradeCheck tradeRun() => _Trades(ledger.entryValidator.tradeRun());

  @override
  FoundOn? rateFoundOn(String currency, DateTime day) =>
      ledger.marketData.rateOn(currency, day)?.found;

  @override
  int? toHomeOn(int amount, String currency, DateTime day) =>
      ledger.marketData.toHomeOn(amount, currency, day);

  @override
  bool holdsRecurring(String id) => ledger.recurring.byId(id) != null;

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

/// Adds what [found] holds with [commands], its new accounts and categories
/// with its entries, as one change; the [Undo] takes it back (D82).
Undo addImport(EntryCommands commands, Import found) => commands.addAll(
  found.entries,
  accounts: found.accounts,
  categories: found.categories,
);

/// [readCsvText] on a worker isolate, as the import page reads a long
/// file (`importCsvApart`'s `apart`).
Future<CsvRead> readApart(String text) => compute(readCsvText, text);

/// Whether a slice of reading ([importSlice]) is spent since it last
/// said so, for `importCsvApart`'s `due`: the screen is drawn then.
bool Function() sliceDue() {
  final slice = Stopwatch()..start();
  return () {
    if (slice.elapsed <= importSlice) return false;
    slice.reset();
    return true;
  };
}
