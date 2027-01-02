import 'dart:async' show StreamIterator;
import 'dart:isolate';

import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart' show AmountProblem;
import 'package:domain/data_exchange.dart' show EInvoiceFile;
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:ledger_import_export/ledger_import_export.dart'
    as reads
    show addImport;
import 'package:ledger_import_export/ledger_import_export.dart' hide addImport;

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/services/entry_validator.dart' show TradeRun;
import '../../../core/messages/amount_messages.dart' show amountProblemMessage;
import '../../../core/messages/validation_messages.dart';

/// What an import reads of a book ([ImportBook]), from the ledger's own
/// readers, services and rules: one source for each answer. Given the
/// parts it reads (docs/architecture.md); the
/// entries lately deleted (`trashed`) are walked once, as it is made.
final class LedgerImports implements ImportBook {
  LedgerImports({
    required this.accountReader,
    required this.categoryReader,
    required this.entryReader,
    required this.queries,
    required this.names,
    required this.validator,
    required this.marketData,
    required this.recurring,
    required Iterable<Entry> trashed,
    required this.today,
    required this.amountsHidden,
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
  final NameService names;
  final EntryValidator validator;
  final MarketDataReader marketData;
  final RecurringReader recurring;
  final String Function() _newId;
  final _trashed = <String>{};
  final _trashedGroups = <String>{};

  @override
  final DateTime today;

  @override
  final bool amountsHidden;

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
  Iterable<List<Entry>> get newestMonths =>
      // Exception to as-of-today: an export of every day.
      entryReader.newestMonths;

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
  Entry? lastAt(String shop) => names.lastAt(shop);

  @override
  String? categoryAt(String shop) => names.categoryAt(shop);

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
  String explain(RecordIssue issue) =>
      validationMessage(issue, figures: !amountsHidden);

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

/// The entries' [commands] as an import adds to them ([ImportWrites]).
class LedgerImportWrites implements ImportWrites {
  LedgerImportWrites(this.commands);

  final EntryCommands commands;

  @override
  Undo addAll(
    List<Entry> entries, {
    List<Account> accounts = const [],
    List<Category> categories = const [],
    List<Entry> marking = const [],
    void Function(int marked)? marked,
  }) => commands.addAll(
    entries,
    accounts: accounts,
    categories: categories,
    marking: marking,
    marked: marked,
  );
}

/// Adds what [found] holds with [commands] (the module's `addImport`), its
/// new accounts and categories with its entries, as one change; the
/// [Undo] takes it back.
Undo addImport(EntryCommands commands, Import found) =>
    reads.addImport(LedgerImportWrites(commands), found);

/// [readCsvText] on a worker isolate, as the import page reads a long
/// file (`importCsvApart`'s `apart`).
Future<CsvRead> readApart(String text) => compute(readCsvText, text);

/// [readInvoiceText] on a worker isolate, as the import page reads a
/// long e-invoice file (`importInvoicesApart`'s `apart`).
Future<EInvoiceFile?> readInvoicesApart(InvoiceText read) =>
    compute(readInvoiceText, read);

/// Whether a slice of reading is spent, for `importCsvApart`'s `due`, on
/// a stopwatch started now (`sliceDueOn`). [elapsed] stands
/// in for the stopwatch in a test: the real one keeps running while a
/// loaded host leaves the test's thread waiting, so a slice could be
/// spent between two calls a test made at once.
bool Function() sliceDue({Duration Function()? elapsed}) {
  if (elapsed != null) return sliceDueOn(elapsed);
  final watch = Stopwatch()..start();
  return sliceDueOn(() => watch.elapsed);
}

/// [writeExport] on a worker isolate, as an export writes its file
/// (`ImportLooks.writeApart`): the worker is given the
/// accounts and then the entries, [exportChunk] at a time, the screen
/// drawn whenever a slice is spent ([sliceDue]), never the ledger; it
/// writes the file once it has them all, and hands it back whole
/// (`Isolate.exit`, nothing copied). Sent at once, 100,000 entries held
/// the screen for about 250 ms while they were copied. Fewer than
/// [exportApartFrom] entries, or on the web, with no worker to give it to,
/// the file is written at once.
Future<String> writeApart(CsvExport export) async {
  if (kIsWeb || export.entries.length < exportApartFrom) {
    return writeExport(export);
  }
  final back = ReceivePort();
  try {
    await Isolate.spawn(
      _writeExportApart,
      (back.sendPort, export.accounts),
      onError: back.sendPort,
      onExit: back.sendPort,
    );
    final replies = StreamIterator(back);
    await replies.moveNext();
    final inbox = replies.current as SendPort;
    final entries = export.entries;
    final due = sliceDue();
    for (var at = 0; at < entries.length; at += exportChunk) {
      final end = at + exportChunk < entries.length
          ? at + exportChunk
          : entries.length;
      inbox.send(entries.sublist(at, end));
      if (due()) await Future<void>.delayed(Duration.zero);
    }
    inbox.send(null);
    await replies.moveNext();
    return switch (replies.current) {
      final String text => text,
      // What the worker threw ([Isolate.addErrorListener]), or its end
      // without a file: never its words, which may hold the book's.
      final reply => throw StateError(
        reply == null ? 'export ended without a file' : 'export failed',
      ),
    };
  } finally {
    back.close();
  }
}

/// How many entries [writeApart] sends the worker in one message: a few
/// milliseconds of copying.
const exportChunk = 1000;

/// From how many entries [writeApart] writes on a worker: fewer are
/// written in about 10 ms on the host, less than starting a worker. Its
/// own measure of an export's rows, not the ledger's `writeApartFrom`
/// (records written to the database on a worker), though the two are
/// the same number today.
const exportApartFrom = 500;

/// The worker of [writeApart]: its inbox sent back first, then the
/// entries gathered until a null, then the file written and handed back.
Future<void> _writeExportApart((SendPort, Map<String, Account>) start) async {
  final (back, accounts) = start;
  final inbox = ReceivePort();
  back.send(inbox.sendPort);
  final entries = <Entry>[];
  await for (final chunk in inbox) {
    if (chunk is! List<Entry>) break;
    entries.addAll(chunk);
  }
  Isolate.exit(back, writeExport((accounts: accounts, entries: entries)));
}
