// Exception to shared words: a CSV's columns and kinds are a file
// format; they keep their spelling whatever the screens come to say.
import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/money/amount_parser.dart'
    show AmountOk, AmountProblem, AmountRefused;
import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:domain/data_exchange.dart';
import 'package:flutter/foundation.dart' show compute, visibleForTesting;

import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart';
import '../../../core/messages/import_messages.dart';
import '../../../core/messages/validation_messages.dart';
import '../../entries/model/invoices.dart';
import 'import_lines.dart' show SpendingSigns;
import 'import_reader.dart';

export 'import_lines.dart' show SpendingSigns, signedSpendingAtLeast;

/// The parts of the book an import reads: what is there already, to
/// leave out what it holds and to add what it lacks, and new ids
/// (docs/adr/0013-models-take-what-they-use.md).
final class ImportBook {
  ImportBook({
    required this.accounts,
    required this.categories,
    required this.entries,
    required this.entryQueryService,
    required this.entryValidator,
    required this.marketData,
    required this.recurring,
    required this.inTrash,
    required this.groupInTrash,
    required this.today,
    required this._newId,
  });

  /// The book's today: a day read later than an entry may be dated on it
  /// is refused (r13 F6).
  final DateTime today;

  final AccountReader accounts;
  final CategoryReader categories;
  final EntryReader entries;
  final EntryQueryService entryQueryService;
  final EntryValidator entryValidator;
  final MarketDataReader marketData;

  /// The recurring items an entry read may book.
  final RecurringReader recurring;

  /// Whether an entry of the id given was deleted lately: that id is not given to
  /// an entry read, so putting it back never meets another of that id.
  final bool Function(String id) inTrash;

  /// Whether an entry deleted lately was of the group given: that group
  /// is not given to an entry read, so putting it back never joins it.
  final bool Function(String group) groupInTrash;
  final String Function() _newId;

  Account account(String id) => accounts.resolve(id);

  String newId() => _newId();

  /// Whether the invoice [number] of [day] is in the book already, by
  /// its number or as an invoice entry of that day, [shop] and [amount]
  /// ([hasInvoice]).
  bool holdsInvoice(
    DateTime day,
    String number, {
    required String shop,
    required int amount,
  }) => hasInvoice(entries, day, number, shop: shop, amount: amount);
}

/// What an import found: the entries to add, the accounts and categories
/// they name that the book does not have yet, and the lines left out, as
/// already in the book or unusable.
final class Import {
  const Import(
    this.entries,
    this.skipped, {
    this.accounts = const [],
    this.categories = const [],
    this.problems = const [],
    this.estimated = const {},
    this.signs = SpendingSigns.none,
  });

  final List<Entry> entries;

  /// How the file writes its 支出 amounts (D139), as the preview says
  /// ([plainSpendingWords], [signedSpendingWords]).
  final SpendingSigns signs;

  /// What the preview says of [signs]; null for a file with no 支出.
  String? get signsWords => switch (signs) {
    SpendingSigns.none => null,
    SpendingSigns.plain => plainSpendingWords,
    SpendingSigns.signed => signedSpendingWords,
  };
  final int skipped;
  final List<Account> accounts;
  final List<Category> categories;

  /// The entries, by id, whose worth at home is an estimate at today's
  /// rate (R5, D123), as their row says ([importEstimatedWords]): how
  /// the rate was found, no board of their day or a recent day before it
  /// being kept.
  final Map<String, FoundOn> estimated;

  /// Why each line was left out, such as 「第 3 行：日期看不懂」, as
  /// 略過 N 行 lists them.
  final List<String> problems;

  /// What these entries change the book by, by currency (review 53 4):
  /// income and cash dividends add, spending takes away, each in its
  /// account's currency ([currencyOf] an account of the book; one this
  /// import adds is found among [accounts]). Transfers and trades only
  /// move money between accounts and are left out. NT\$ first, the rest
  /// in the order they first appear.
  Map<String, int> totals(String Function(String account) currencyOf) {
    final made = {for (final a in accounts) a.id: a.currency};
    final sums = <String, int>{homeCode: 0};
    for (final e in entries) {
      final sign = switch (e.type) {
        EntryType.income || EntryType.dividend => 1,
        EntryType.expense => -1,
        _ => 0,
      };
      if (sign == 0) continue;
      final currency = made[e.account] ?? currencyOf(e.account);
      sums[currency] = (sums[currency] ?? 0) + sign * e.amount;
    }
    return {
      for (final MapEntry(:key, :value) in sums.entries)
        if (value != 0 || key == homeCode) key: value,
    };
  }

  /// This import with only the entries at [kept] (their places in
  /// [entries]), and only the new accounts and categories those use.
  Import only(Set<int> kept) {
    final chosen = [
      for (final (i, e) in entries.indexed)
        if (kept.contains(i)) e,
    ];
    final accountsUsed = {
      for (final e in chosen) ...[e.account, ?e.to],
    };
    final categoriesUsed = {
      for (final e in chosen) ...[
        e.category,
        for (final (name, _) in e.parts) name,
      ],
    };
    return Import(
      chosen,
      skipped,
      accounts: [
        for (final a in accounts)
          if (accountsUsed.contains(a.id)) a,
      ],
      categories: [
        for (final c in categories)
          if (categoriesUsed.contains(c.name)) c,
      ],
      problems: problems,
      estimated: {for (final e in chosen) e.id: ?estimated[e.id]},
      signs: signs,
    );
  }
}

/// Adds what [found] holds with [commands], its new accounts and categories
/// with its entries, as one change; the [Undo] takes it back (D82).
Undo addImport(EntryCommands commands, Import found) => commands.addAll(
  found.entries,
  accounts: found.accounts,
  categories: found.categories,
);

/// The kind of line [e] is written as.
LineKind lineKindOf(Entry e) => switch (e) {
  Entry(isRefund: true) => LineKind.refund,
  Entry(type: EntryType.expense) => LineKind.expense,
  Entry(type: EntryType.income) => LineKind.income,
  Entry(type: EntryType.transfer) => LineKind.transfer,
  Entry(type: EntryType.buy) => LineKind.buy,
  Entry(type: EntryType.sell) => LineKind.sell,
  Entry(type: EntryType.dividend, split: true) => LineKind.split,
  Entry(type: EntryType.dividend, shares: < 0) => LineKind.cut,
  Entry(type: EntryType.dividend, shares: > 0) => LineKind.stock,
  Entry(type: EntryType.dividend) => LineKind.cash,
};

/// How the file writes an entry's [mark] (D52).
LineMark? _lineMark(EntryMark? mark) => switch (mark) {
  null => null,
  EntryMark.reward => LineMark.reward,
  EntryMark.annualFee => LineMark.annualFee,
  EntryMark.invoice => LineMark.invoice,
};

/// The entry's mark a file's [mark] names.
EntryMark? entryMarkOf(LineMark? mark) => switch (mark) {
  null => null,
  LineMark.reward => EntryMark.reward,
  LineMark.annualFee => EntryMark.annualFee,
  LineMark.invoice => EntryMark.invoice,
};

/// [entries] in the order a file holds them: by day, a refund after the
/// spending of its day, and otherwise in the order given, so the same
/// book writes the same file and a file read back writes itself again.
List<Entry> exportOrder(Iterable<Entry> entries) {
  final placed = [...entries.indexed]
    ..sort((a, b) {
      final byDay = a.$2.date.compareTo(b.$2.date);
      if (byDay != 0) return byDay;
      final refunds = (a.$2.isRefund ? 1 : 0) - (b.$2.isRefund ? 1 : 0);
      return refunds != 0 ? refunds : a.$1.compareTo(b.$1);
    });
  return [for (final (_, e) in placed) e];
}

/// [entries] ([exportOrder]) as CSV with the header line of
/// [ExchangeColumn], which Excel opens as UTF-8. Every kind of entry is
/// written with what it takes to read it back as it was: amounts in their
/// account's currency, after its code when that is not NT$ (`USD 12.50`,
/// IMP-02), a split as 分類=金額;分類=金額, fees and taxes in NT$, its id,
/// and the ids of what it refunds, is written with and books.
String toCsv(AccountReader accounts, List<Entry> entries) => writeCsv([
  exchangeHeader,
  for (final e in exportOrder(entries)) _row(accounts, e),
]);

List<String> _row(AccountReader accounts, Entry e) {
  final account = accounts.resolve(e.account);
  final to = e.to == null ? null : accounts.resolve(e.to!);
  final currency = account.currency;
  final received = e.received;
  String cell(ExchangeColumn column) => switch (column) {
    ExchangeColumn.date => ExchangeColumn.date.cell.write(
      BusinessDate.of(e.date),
    ),
    ExchangeColumn.kind => ExchangeColumn.kind.cell.write(lineKindOf(e)),
    // An amount in another currency than NT\$ names it (IMP-02).
    ExchangeColumn.amount => ExchangeColumn.amount.cell.write(
      e.amount,
      currency,
      coded: account.foreign,
    ),
    ExchangeColumn.account => ExchangeColumn.account.cell.write(account.name),
    ExchangeColumn.into => ExchangeColumn.into.cell.write(to?.name),
    ExchangeColumn.category => ExchangeColumn.category.cell.write(
      e.category,
      e.parts,
      currency,
    ),
    ExchangeColumn.merchant => ExchangeColumn.merchant.cell.write(e.merchant),
    ExchangeColumn.tags => ExchangeColumn.tags.cell.write(e.tags),
    ExchangeColumn.note => ExchangeColumn.note.cell.write(e.note),
    ExchangeColumn.code => ExchangeColumn.code.cell.write(e.holding),
    ExchangeColumn.shares => ExchangeColumn.shares.cell.write(e.shares.abs()),
    // A trade's fee and tax are in NT$.
    ExchangeColumn.fee => ExchangeColumn.fee.cell.write(
      e.fee == 0 ? null : e.fee,
      homeCode,
    ),
    ExchangeColumn.tax => ExchangeColumn.tax.cell.write(
      e.tax == 0 ? null : e.tax,
      homeCode,
    ),
    ExchangeColumn.installments => ExchangeColumn.installments.cell.write(
      e.installments,
    ),
    // What reached a foreign account names its currency, and is written
    // when it is the amount sent, so the file says what the account is
    // kept in (IMP-02).
    ExchangeColumn.received => ExchangeColumn.received.cell.write(
      switch (to) {
        null => null,
        Account(foreign: true) => received ?? e.amount,
        _ => received,
      },
      to?.currency ?? homeCode,
      coded: to?.foreign ?? false,
    ),
    ExchangeColumn.home => ExchangeColumn.home.cell.write(e.home, homeCode),
    ExchangeColumn.costing => ExchangeColumn.costing.cell.write(
      average: e.type == EntryType.sell && e.average,
    ),
    ExchangeColumn.dayTrade => ExchangeColumn.dayTrade.cell.write(e.dayTrade),
    ExchangeColumn.mark => ExchangeColumn.mark.cell.write(_lineMark(e.mark)),
    ExchangeColumn.id => ExchangeColumn.id.cell.write(e.id),
    ExchangeColumn.refundOf => ExchangeColumn.refundOf.cell.write(e.refundOf),
    ExchangeColumn.group => ExchangeColumn.group.cell.write(e.group),
    ExchangeColumn.recurring => ExchangeColumn.recurring.cell.write(
      e.recurring,
    ),
  };
  return [for (final column in ExchangeColumn.values) cell(column)];
}

/// The day [read], as a UTC midnight; null when it was refused.
DateTime? utcDayOf(ImportDay read) => switch (read) {
  DayRead(date: BusinessDate(:final year, :final month, :final day)) =>
    DateTime.utc(year, month, day),
  DayRefused() => null,
};

/// The amount in [column] of a line, read by [cell], in [currency]: its
/// minor units (null when left empty), or why it is not an amount.
(int?, String?) readCellAmount(
  String Function(ExchangeColumn) cell,
  ExchangeColumn<AmountCell> column, [
  String currency = homeCode,
]) => switch (column.cell.read(cell(column), currency)) {
  AmountOk(:final minor) => (minor, null),
  AmountRefused(problem: AmountProblem.empty) => (null, null),
  AmountRefused(:final problem) => (
    null,
    unreadableColumn(column.name, problem),
  ),
};

/// Every kind of entry in [text], CSV with a header naming at least the
/// required columns ([ExchangeColumn.required]: 日期 and 金額); the other
/// columns of [toCsv] are read when there. Without a type a negative
/// amount is spending. An account or category the book does not have is
/// added, its kind told by its name (信用卡, 現金, 錢包…); a line without
/// an account goes to [fallback]. A line whose 編號 the book has, or that
/// matches an entry already in the book, is left out, and so is one the
/// book would refuse, such as a sale of more shares than are held then.
///
/// A quote left open, or words after a closing one, leave the whole file
/// out, naming the line: the rest of it is never run into one cell. Each
/// line left out is named by the line of the file it is on, blank lines
/// and line breaks inside quoted words counted.
///
/// The same pipeline as [importCsvApart], all at once: for the tests
/// (the baseline among them); the app imports with [importCsvApart].
@visibleForTesting
Import importCsv(
  ImportBook book,
  String text, {
  required String fallback,
  SpendingSigns? signs,
}) => switch (_readCsv(text)) {
  (rows: final rows?, unreadable: _) => _importing(
    book,
    rows,
    fallback,
    signs,
  ).last!,
  (rows: _, :final unreadable) => _unreadableFile(unreadable!),
};

/// [importCsv] without holding the screen still: a long [text] is read
/// as CSV on a worker isolate, and its lines are read a slice of time at
/// a time ([importSlice]), the screen drawn between slices. [signs]
/// reads the file's 支出 the way the person chose in the preview, in
/// place of the way found from its lines (review 70, 2).
Future<Import> importCsvApart(
  ImportBook book,
  String text, {
  required String fallback,
  SpendingSigns? signs,
}) async {
  final read = text.length < readApartFrom
      ? _readCsv(text)
      : await compute(_readCsv, text);
  final rows = read.rows;
  if (rows == null) return _unreadableFile(read.unreadable!);
  final slice = Stopwatch()..start();
  Import? found;
  for (final step in _importing(book, rows, fallback, signs)) {
    found = step;
    if (slice.elapsed > importSlice) {
      await Future<void>.delayed(Duration.zero);
      slice.reset();
    }
  }
  return found!;
}

/// From how many characters [importCsvApart] reads a file as CSV on a
/// worker isolate: a shorter one is read in a few milliseconds.
const readApartFrom = 100000;

// Exception to the motion scale: a share of a frame's time, not a
// movement.
/// How long [importCsvApart] reads lines before the screen is drawn:
/// half a frame at 60 Hz.
const importSlice = Duration(milliseconds: 8);

/// [text] read as CSV: its records, or the line of a quote that cannot be
/// read.
({List<CsvRecord>? rows, int? unreadable}) _readCsv(String text) {
  try {
    return (rows: readCsvRecords(text), unreadable: null);
  } on CsvFormatException catch (error) {
    // Said to the person: the file is left as it is rather than guessed at.
    return (rows: null, unreadable: error.line);
  }
}

/// The whole file left out for a quote that cannot be read on [line].
Import _unreadableFile(int line) =>
    Import(const [], 1, problems: [unreadableFileWords(line)]);

/// The steps of importing [rows]: null after each line read, then what
/// was found, last.
Iterable<Import?> _importing(
  ImportBook book,
  List<CsvRecord> rows,
  String fallback, [
  SpendingSigns? chosen,
]) sync* {
  if (rows.isEmpty) {
    yield const Import([], 0);
    return;
  }
  final head = ExchangeHeader(rows.first.cells);
  if (head.missing.isNotEmpty) {
    yield Import(const [], rows.length, problems: [importHeaderWords]);
    return;
  }
  // The file's way with the sign of 支出, from all its lines first (D139).
  var spending = 0;
  var negative = 0;
  // A step a line, as the reading below: one pass over a long file at
  // once would hold the screen (the import gate).
  for (final (line: _, cells: row) in rows.skip(1)) {
    yield null;
    String cell(ExchangeColumn column) => head.cell(row, column);
    if (ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind)) case KindNamed(
      kind: LineKind.expense,
    )) {
      final text = cell(ExchangeColumn.amount);
      final (value, _) = readCellAmount(
        cell,
        ExchangeColumn.amount,
        AmountCell.codeOf(text) ?? homeCode,
      );
      if (value == null || value == 0) continue;
      spending++;
      if (value < 0) negative++;
    }
  }
  final reader = ImportReader(
    book,
    fallback,
    signs: spending == 0
        ? SpendingSigns.none
        : chosen ?? SpendingSigns.of(negative, spending),
  );
  for (final (:line, cells: row) in rows.skip(1)) {
    final problem = reader.read((column) => head.cell(row, column), line: line);
    if (problem != null) reader.skip(line, problem);
    yield null;
  }
  yield* reader.result();
}

/// The open NT$ account [shop] was last paid from, if any.
String? _usualAccount(ImportBook book, String shop) {
  final last = shop.isEmpty ? null : book.entryQueryService.lastAt(shop);
  if (last == null) return null;
  final account = book.account(last.account);
  if (account.archived || account.currency != homeCode) return null;
  if (!book.accounts.contains(account.id)) return null;
  return account.id;
}

/// Spending at [shop] on [day] for the invoice [number], noted with its
/// first item and how many there were.
Entry invoiceEntry(
  ImportBook book,
  String account,
  DateTime day,
  String shop,
  String number,
  List<String> bought,
  int value,
) {
  return Entry(
    id: book.newId(),
    date: day,
    type: EntryType.expense,
    amount: value,
    // The account the shop was last paid from, while it is open and in
    // NT$; the one chosen for the import otherwise.
    account: _usualAccount(book, shop) ?? account,
    category: guessCategory(
      book.entryQueryService,
      book.categories,
      shop,
      bought.join(' '),
    ),
    note: invoiceNote(bought, number),
    merchant: shop,
    tags: const [Words.invoice],
    mark: EntryMark.invoice,
  );
}

/// Spending from a Ministry of Finance e-invoice file, read by the one
/// reader of them ([readInvoiceFile]): the 消費明細 CSV, with a 發票號碼
/// column, or a carrier's M and D lines. Each invoice becomes spending on
/// [account] at the shop, noted with its invoice number; void ones and
/// invoices already in the book are left out, and so is one the reader
/// refuses, named. What is left out is listed in the order of the file.
Import importInvoices(ImportBook book, String text, {required String account}) {
  final found = _invoices(book, text, account: account);
  // Each is checked as one typed in would be: an invoice is in NT$, so a
  // foreign-currency account, for one, is refused rather than recorded at
  // the wrong value.
  if (book.account(account).currency != homeCode) {
    return Import(
      const [],
      found.skipped + found.entries.length,
      problems: const [invoiceForeignAccountWords],
    );
  }
  final kept = <Entry>[];
  final problems = [...found.problems];
  var skipped = found.skipped;
  for (final entry in found.entries) {
    final failure = book.entryValidator.validate(entry, holdings: false);
    final problem = failure == null ? null : validationMessage(failure);
    if (problem == null) {
      kept.add(entry);
    } else {
      skipped++;
      problems.add('${entry.merchant}：$problem');
    }
  }
  return Import(kept, skipped, problems: problems);
}

/// The invoices of [text] as spending on [account], those the reader
/// refuses or the book has already left out, with why, by their lines.
/// A CSV row the reader cannot read leaves the whole file out.
Import _invoices(ImportBook book, String text, {required String account}) {
  final file = readableInvoiceFile(
    text,
    latest: BusinessDate.of(latestEntryDay(book.today)),
  );
  // Said to the person as a problem of the file.
  if (file == null) {
    return const Import([], 1, problems: [invoiceUnreadableWords]);
  }
  final entries = <Entry>[];
  final left = <(int, String)>[
    for (final (:number, :seller, :line, :why) in file.refused)
      (line, '${number.isEmpty ? seller : number}：${invoiceRefusalWords(why)}'),
  ];
  for (final invoice in file.invoices) {
    final BusinessDate(:year, :month, :day) = invoice.date;
    final date = DateTime.utc(year, month, day);
    final number = invoice.number;
    final value = invoice.amount.minorUnits.toInt();
    // The file holds each number once (readInvoiceFile).
    if (value <= 0 ||
        book.holdsInvoice(date, number, shop: invoice.seller, amount: value)) {
      final why = value <= 0 ? importAmountWords : importAlreadyWords;
      left.add((
        invoice.line,
        '${number.isEmpty ? invoice.seller : number}：$why',
      ));
      continue;
    }
    entries.add(
      invoiceEntry(
        book,
        account,
        date,
        invoice.seller,
        number,
        invoice.items,
        value,
      ),
    );
  }
  final byLine = [...left.indexed]
    ..sort((a, b) {
      final at = a.$2.$1.compareTo(b.$2.$1);
      return at != 0 ? at : a.$1.compareTo(b.$1);
    });
  return Import(
    entries,
    left.length,
    problems: [for (final (_, (_, why)) in byLine) why],
  );
}
