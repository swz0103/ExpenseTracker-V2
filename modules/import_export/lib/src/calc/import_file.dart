// Exception to shared words: a CSV's columns and kinds are a file
// format; they keep their spelling whatever the screens come to say.
import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/time/work_slice.dart';
import 'package:design/words/words.dart';
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'exchange_cells.dart';
import 'import.dart';
import 'import_account_notes.dart' show accountNameOf;
import 'import_lines.dart' show SpendingSigns, UntypedReading, accountKindNamed;
import 'import_accounts.dart';
import 'import_reader.dart';
import 'invoices.dart';

export 'exchange_cells.dart';
export 'import.dart';
export 'import_lines.dart'
    show SpendingSigns, UntypedReading, signedSpendingAtLeast;

/// [entries] ([exportOrder]) as CSV with the header line of
/// [ExchangeColumn], which Excel opens as UTF-8. Every kind of entry is
/// written with what it takes to read it back as it was: amounts in their
/// account's currency, after its code when that is not NT$ (`USD 12.50`),
/// a split as 分類=金額;分類=金額, fees and taxes in NT$, what a share was
/// traded at where the book keeps it ([Entry.price]), its id,
/// the ids of what it refunds, is written with and books, and the ids of
/// its accounts, so two of one name are told apart. A column few books
/// use is left out of a file that has no use for it
/// ([ExchangeColumn.whenUsed]).
///
/// Each account's kind is written when the name of one of them does not say
/// it ([accountKindNamed]), as it is what a book without it adds.
String toCsv(Account Function(String id) accountOf, List<Entry> entries) {
  final accounts = {
    for (final e in entries) ...[e.account, ?e.to],
  }.map(accountOf);
  final kinds = accounts.any(
    (a) => accountKindNamed(accountNameOf(a)) != a.kind,
  );
  return writeCsv(
    exchangeTable([
      for (final e in exportOrder(entries)) _row(accountOf, e, kinds: kinds),
    ]),
  );
}

List<String> _row(
  Account Function(String id) accountOf,
  Entry e, {
  required bool kinds,
}) {
  final account = accountOf(e.account);
  final to = e.to == null ? null : accountOf(e.to!);
  final currency = account.currency;
  String cell(ExchangeColumn column) => switch (column) {
    ExchangeColumn.date => ExchangeColumn.date.cell.write(
      BusinessDate.of(e.date),
    ),
    ExchangeColumn.kind => ExchangeColumn.kind.cell.write(lineKindOf(e)),
    // An amount in another currency than NT\$ names it.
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
    ExchangeColumn.received => _receivedCell(e, to),
    ExchangeColumn.home => ExchangeColumn.home.cell.write(e.home, homeCode),
    ExchangeColumn.costing => ExchangeColumn.costing.cell.write(
      average: e.type == EntryType.sell && e.average,
    ),
    ExchangeColumn.dayTrade => ExchangeColumn.dayTrade.cell.write(e.dayTrade),
    ExchangeColumn.mark => ExchangeColumn.mark.cell.write(lineMarkOf(e.mark)),
    ExchangeColumn.id => ExchangeColumn.id.cell.write(e.id),
    ExchangeColumn.refundOf => ExchangeColumn.refundOf.cell.write(e.refundOf),
    ExchangeColumn.group => ExchangeColumn.group.cell.write(e.group),
    ExchangeColumn.recurring => ExchangeColumn.recurring.cell.write(
      e.recurring,
    ),
    // Two accounts of one name told apart.
    ExchangeColumn.accountId => ExchangeColumn.accountId.cell.write(account.id),
    ExchangeColumn.intoId => ExchangeColumn.intoId.cell.write(to?.id),
    ExchangeColumn.loanPeriod => ExchangeColumn.loanPeriod.cell.write(
      e.loanPeriod ?? 0,
    ),
    ExchangeColumn.settles => ExchangeColumn.settles.cell.write(e.settles),
    // A fee into a loan said to be no interest: read with none, it is.
    ExchangeColumn.feeAs => ExchangeColumn.feeAs.cell.write(
      e.fee > 0 && to?.kind == AccountKind.loan ? e.feeUnder : e.feeAs,
    ),
    ExchangeColumn.accountKind => _kindCell(kinds ? account : null),
    ExchangeColumn.intoKind => _kindCell(kinds ? to : null),
    ExchangeColumn.price => ExchangeColumn.price.cell.write(e.price),
  };
  return [for (final column in ExchangeColumn.values) cell(column)];
}

/// What reached [to]: of a foreign account it names its currency, and is
/// written when it is the amount sent, so the file says what the account
/// is kept in.
String _receivedCell(Entry e, Account? to) => const AmountCell().write(
  switch (to) {
    null => null,
    Account(foreign: true) => e.received ?? e.amount,
    _ => e.received,
  },
  to?.currency ?? homeCode,
  coded: to?.foreign ?? false,
);

String _kindCell(Account? account) => const AccountKindCell().write(
  account == null ? null : fileAccountKindOf(account.kind),
);

/// Every kind of entry in [text], CSV with a header naming at least the
/// required columns ([ExchangeColumn.required]: 日期 and 金額); the other
/// columns of [toCsv] are read when there. Without a type a negative
/// amount is spending. An account or category the book does not have is
/// added, an account's kind as the file says (帳戶種類), else told by its
/// name (信用卡, 現金, 錢包…); a line without an account goes to [fallback].
/// A line whose 編號 the book has, or that
/// matches an entry already in the book, is left out, and so is one the
/// book would refuse, such as a sale of more shares than are held then.
///
/// A quote left open, or words after a closing one, leave the whole file
/// out, naming the line: the rest of it is never run into one cell. Each
/// line left out is named by the line of the file it is on, blank lines
/// and line breaks inside quoted words counted.
///
/// An account is found by the id the app's own file gives it (帳戶編號),
/// else by its name and the currency of the line's amount; a
/// name that is still more than one account of the book is asked about
/// ([Import.asking]), nothing read until the person says which in
/// [accounts].
///
/// The same pipeline as [importCsvApart], all at once: for the tests
/// (the baseline among them); the app imports with [importCsvApart].
Import importCsv(
  ImportBook book,
  String text, {
  required String fallback,
  SpendingSigns? signs,
  UntypedReading? reading,
  Map<AccountKey, String> accounts = const {},
}) => switch (readCsvText(text)) {
  (rows: final rows?, unreadable: _) => _importing(
    book,
    rows,
    fallback,
    signs,
    reading,
    accounts,
  ).last!,
  (rows: _, :final unreadable) => _unreadableFile(unreadable!),
};

/// [importCsv] without holding the screen still: a long [text] is read
/// as CSV by [apart] (on a worker isolate: `compute` of [readCsvText]),
/// and the screen is drawn whenever [due] says a slice ([workSlice]) is
/// spent, and its lines are read a slice of time at
/// a time ([workSlice]), the screen drawn between slices. [signs]
/// reads the file's 支出 the way the person chose in the preview, in
/// place of the way found from its lines; [accounts] are
/// the person's answers to [Import.asking].
Future<Import> importCsvApart(
  ImportBook book,
  String text, {
  required String fallback,
  required Future<CsvRead> Function(String text) apart,
  required bool Function() due,
  SpendingSigns? signs,
  UntypedReading? reading,
  Map<AccountKey, String> accounts = const {},
}) async {
  final read = text.length < readApartFrom
      ? readCsvText(text)
      : await apart(text);
  final rows = read.rows;
  if (rows == null) return _unreadableFile(read.unreadable!);
  Import? found;
  for (final step in _importing(
    book,
    rows,
    fallback,
    signs,
    reading,
    accounts,
  )) {
    found = step;
    if (due()) await Future<void>.delayed(Duration.zero);
  }
  return found!;
}

/// The most characters of pasted text an import reads: about what the
/// largest file it takes holds (a year of bank or e-invoice lines is far
/// less), so a paste cannot hold the phone longer than a file could.
const importPasteMaxChars = 10 * 1024 * 1024;

/// From how many characters [importCsvApart] reads a file as CSV on a
/// worker isolate: a shorter one is read in a few milliseconds.
const readApartFrom = 100000;

/// Whether a slice of reading ([workSlice]) is spent, for
/// [importCsvApart]'s `due`: the screen is drawn then. The slice starts
/// again on the first call after a yes, once the screen has been drawn,
/// so a slow frame does not eat the next slice. [now] is
/// the time gone by on a clock the app keeps (a stopwatch), or a test.
bool Function() sliceDueOn(Duration Function() now) {
  var start = now();
  var yielded = false;
  return () {
    if (yielded) {
      start = now();
      yielded = false;
    }
    if (now() - start <= workSlice) return false;
    return yielded = true;
  };
}

/// A file read as CSV: its records, or the line of a quote that cannot
/// be read.
typedef CsvRead = ({List<CsvRecord>? rows, int? unreadable});

/// [text] read as CSV: its records, or the line of a quote that cannot be
/// read.
CsvRead readCsvText(String text) {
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
  UntypedReading? reading,
  Map<AccountKey, String> accounts = const {},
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
  // A line with an amount and no 類型, the column missing or the cell
  // blank: what a positive amount is, the person says first;
  // nothing is read, nor guessed, until then. A file
  // of no line is only empty, asked nothing.
  var untyped = false;
  for (final (line: _, cells: row) in rows.skip(1)) {
    yield null;
    String cell(ExchangeColumn column) => head.cell(row, column);
    if (cell(ExchangeColumn.amount).isEmpty) continue;
    if (ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind)) case KindNamed(
      kind: null,
    )) {
      untyped = true;
      break;
    }
  }
  if (untyped && reading == null) {
    yield Import(const [], 0, untyped: true, waiting: rows.length - 1);
    return;
  }
  // The file's way with the sign of 支出, from all its lines first.
  var spending = 0;
  var negative = 0;
  // And the way of the lines with no 類型, for a caution under 正數是支出.
  var blank = 0;
  var blankNegative = 0;
  // The accounts each line names, noted before any is read.
  final found = ImportAccounts(book, fallback, chosen: accounts);
  // A step a line, as the reading below: one pass over a long file at
  // once would hold the screen (the import gate).
  for (final (:line, cells: row) in rows.skip(1)) {
    yield null;
    String cell(ExchangeColumn column) => head.cell(row, column);
    found.note(cell, line: line);
    final kind = ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind));
    final counted = switch (kind) {
      KindNamed(kind: LineKind.expense) => true,
      KindNamed(kind: null) => untyped,
      _ => false,
    };
    if (!counted) continue;
    final text = cell(ExchangeColumn.amount);
    final (value, _) = readCellAmount(
      book,
      cell,
      ExchangeColumn.amount,
      AmountCell.codeOf(text) ?? homeCode,
    );
    if (value == null || value == 0) continue;
    if (kind case KindNamed(kind: LineKind.expense)) {
      spending++;
      if (value < 0) negative++;
    } else {
      blank++;
      if (value < 0) blankNegative++;
    }
  }
  final reader = ImportReader(
    book,
    fallback,
    reading: untyped ? reading : null,
    mostlyNegative:
        SpendingSigns.of(blankNegative, blank) == SpendingSigns.signed,
    // Most negative but too few to tell: the negative ones
    // read as income are asked about.
    fewSigned:
        chosen == null &&
        negative * 2 > spending &&
        SpendingSigns.of(negative, spending) == SpendingSigns.plain,
    signs: spending == 0
        ? SpendingSigns.none
        : chosen ?? SpendingSigns.of(negative, spending),
    negativeSpending: negative > 0,
    accounts: found,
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
  final last = shop.isEmpty ? null : book.lastAt(shop);
  if (last == null) return null;
  final account = book.account(last.account);
  if (account.archived || account.currency != homeCode) return null;
  if (!book.holdsAccount(account.id)) return null;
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
      book.categoryAt(shop),
      () => book.categoriesFor(income: false),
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
///
/// The same pipeline as [importInvoicesApart], all at once: for the
/// tests; the app imports with [importInvoicesApart].
Import importInvoices(
  ImportBook book,
  String text, {
  required String account,
}) => _invoicing(
  book,
  text,
  readInvoiceText(_invoiceText(book, text)),
  account: account,
).last!;

/// [importInvoices] without holding the screen still, as
/// [importCsvApart] reads a CSV: a long [text] is read by [apart] (on a
/// worker isolate: `compute` of [readInvoiceText]), and the invoices are
/// matched to the book a slice of time at a time, the screen drawn
/// whenever [due] says a slice is spent.
Future<Import> importInvoicesApart(
  ImportBook book,
  String text, {
  required String account,
  required Future<EInvoiceFile?> Function(InvoiceText read) apart,
  required bool Function() due,
}) async {
  final read = _invoiceText(book, text);
  final file = text.length < readApartFrom
      ? readInvoiceText(read)
      : await apart(read);
  Import? found;
  for (final step in _invoicing(book, text, file, account: account)) {
    found = step;
    if (due()) await Future<void>.delayed(Duration.zero);
  }
  return found!;
}

/// An e-invoice file's text, and the last day an invoice of it may be
/// dated: what [readInvoiceText] reads, on a worker isolate for a long
/// one.
typedef InvoiceText = ({String text, BusinessDate latest});

InvoiceText _invoiceText(ImportBook book, String text) =>
    (text: text, latest: BusinessDate.of(latestEntryDay(book.today)));

/// The invoices of [read] ([readableInvoiceFile]), or null for a file
/// that cannot be read at all.
EInvoiceFile? readInvoiceText(InvoiceText read) =>
    readableInvoiceFile(read.text, latest: read.latest);

/// The steps of importing the invoices of [file], read from [text], on
/// [account]: null after each invoice, then what was found, last.
Iterable<Import?> _invoicing(
  ImportBook book,
  String text,
  EInvoiceFile? file, {
  required String account,
}) sync* {
  Import? read;
  for (final step in _invoices(book, text, file, account: account)) {
    yield null;
    read = step;
  }
  final found = read!;
  // Each is checked as one typed in would be: an invoice is in NT$, so a
  // foreign-currency account, for one, is refused rather than recorded at
  // the wrong value.
  if (book.account(account).currency != homeCode) {
    yield Import(
      const [],
      found.skipped + found.entries.length,
      problems: const [invoiceForeignAccountWords],
    );
    return;
  }
  final kept = <Entry>[];
  final problems = [...found.problems];
  var skipped = found.skipped;
  for (final entry in found.entries) {
    yield null;
    final failure = book.validate(entry, holdings: false);
    final problem = failure == null ? null : book.explain(failure);
    if (problem == null) {
      kept.add(entry);
    } else {
      skipped++;
      problems.add('${entry.merchant}：$problem');
    }
  }
  yield Import(kept, skipped, problems: problems);
}

/// The invoices of [file], read from [text], as spending on [account],
/// those the reader refuses or the book has already left out, with why,
/// by their lines: null after each invoice, then what was found, last.
/// A CSV row the reader cannot read leaves the whole file out; a text
/// with no invoice line at all is said to be no e-invoice file, how many
/// lines it has.
Iterable<Import?> _invoices(
  ImportBook book,
  String text,
  EInvoiceFile? file, {
  required String account,
}) sync* {
  // Said to the person as a problem of the file.
  if (file == null) {
    yield const Import([], 1, problems: [invoiceUnreadableWords]);
    return;
  }
  if (file.invoices.isEmpty && file.refused.isEmpty) {
    final lines = [
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty) line,
    ].length;
    yield Import(
      const [],
      lines,
      problems: [if (lines > 0) invoiceNothingReadWords(lines)],
    );
    return;
  }
  final entries = <Entry>[];
  final left = <(int, String)>[
    for (final (:number, :seller, :line, :why) in file.refused)
      (line, '${number.isEmpty ? seller : number}：${invoiceRefusalWords(why)}'),
  ];
  for (final invoice in file.invoices) {
    yield null;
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
  yield Import(
    entries,
    left.length,
    problems: [for (final (_, (_, why)) in byLine) why],
  );
}
