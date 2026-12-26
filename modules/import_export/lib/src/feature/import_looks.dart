import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart' show Glyph;
import 'package:flutter/widgets.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_entries/model.dart' show Entry;
import 'package:shell/book.dart';

import '../calc/export_file.dart' show CsvExport;

import 'package:domain/data_exchange.dart' show EInvoiceFile;

import '../calc/import_file.dart' show CsvRead, InvoiceText;
import '../model/import_book.dart';
import '../model/import_reads.dart';

/// What the app draws and does for 匯入與匯出: the account asked for
/// when the book has none, its pickers, how a refusal and a failure are
/// said and where a failure is kept, how an entry's amount reads on a
/// row, and the words of a rate too old to use. Given once, at the
/// composition root.
final class ImportLooks {
  const ImportLooks({
    required this.ensureAccount,
    required this.pickAccount,
    required this.pickDate,
    required this.refusalShown,
    required this.problemNote,
    required this.record,
    required this.entryMark,
    required this.entryAmount,
    required this.entrySpoken,
    required this.entryTone,
    required this.boardTooOld,
    required this.fileTooLarge,
    required this.readApart,
    required this.readInvoicesApart,
    required this.sliceDue,
    required this.writeApart,
  });

  /// Whether `book` has an account to import into, after offering to
  /// add one when it has none.
  final Future<bool> Function(BuildContext context, BookView book)
  ensureAccount;

  /// The account chosen of `among`, under `title`, `selected` marked;
  /// null when the person leaves.
  final Future<String?> Function(
    BuildContext context, {
    required String title,
    required String selected,
    required List<Account> among,
  })
  pickAccount;

  /// The day chosen under `title`, no later than `latest`; null when the
  /// person leaves.
  final Future<DateTime?> Function(
    BuildContext context, {
    required String title,
    required DateTime selected,
    required DateTime latest,
    DateTime? today,
  })
  pickDate;

  /// Runs `command`; when the book refuses it, says why and returns false.
  final bool Function(BuildContext context, void Function() command)
  refusalShown;

  /// What the person is told when a step failed, with the error.
  final String Function(String what, Object error) problemNote;

  /// Keeps the error of a step in the error log, with where it was thrown
  /// when known (review 113, R113-6).
  final void Function(String what, Object error, [StackTrace? stack]) record;

  /// The icon and colour an entry is known by in a list of `book`: its
  /// category's, a new one's too.
  final (Glyph, Color) Function(BookView book, Entry entry) entryMark;

  /// An entry's amount as a row writes it, in `currency`.
  final String Function(Entry entry, {String currency}) entryAmount;

  /// An entry's amount as a screen reader says it, in `currency`.
  final String Function(Entry entry, {String currency}) entrySpoken;

  /// The colour of an entry's amount.
  final Color Function(Entry entry) entryTone;

  /// What a row says of a rate whose board is too old to use.
  final String boardTooOld;

  /// The most bytes a file chosen may hold, when `error` says it held
  /// more; null for any other failure.
  final int? Function(Object error) fileTooLarge;

  /// Reads a file's lines off the screen's isolate (`importCsvApart`'s
  /// `apart`).
  final Future<CsvRead> Function(String text) readApart;

  /// Reads an e-invoice file off the screen's isolate
  /// (`importInvoicesApart`'s `apart`).
  final Future<EInvoiceFile?> Function(InvoiceText read) readInvoicesApart;

  /// A check, started now, of whether a slice of reading is spent
  /// (`importCsvApart`'s `due`).
  final bool Function() Function() sliceDue;

  /// Writes an export's CSV off the screen's isolate (`writeExport` on a
  /// worker, review 86 R86-1), given only its plain values.
  final Future<String> Function(CsvExport export) writeApart;
}

/// The book as 匯入與匯出 reads and changes it: its [reads], the shell's
/// [view] of it (whether amounts are hidden, and to offer an account)
/// and the app's [looks].
final class ImportExportBook {
  const ImportExportBook(this.reads, this.view, this.looks);

  final ImportReads reads;
  final BookView view;
  final ImportLooks looks;

  /// What an import reads of the book now.
  ImportBook importBook() => reads.importBook();

  Shown get _shown => Shown(view.amountsHidden);

  /// [Shown.orDots] on this book.
  String orDots(String text) => _shown.orDots(text);

  /// [Shown.moneyIn] on this book.
  String moneyIn(int minor, String currency) => _shown.moneyIn(minor, currency);

  /// [Shown.moneySigned] on this book.
  String moneySigned(int value) => _shown.moneySigned(value);
}
