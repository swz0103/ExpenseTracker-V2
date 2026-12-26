import 'package:design/feedback.dart';
import 'package:design/glyphs.dart' show Glyph;
import 'package:design/theme.dart' show AppColors;
import 'package:domain/data_exchange.dart';
import 'package:flutter/material.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/export_file.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/feature/import_looks.dart';
import 'package:ledger_import_export/src/model/import_book.dart';
import 'package:ledger_import_export/src/model/import_reads.dart';
import 'package:shell/book.dart';

import 'fake_book.dart';

/// What 匯入與匯出 reads of a [FakeBook]: its accounts, all open, and
/// [files] when given; an import added goes into its entries, or is
/// refused when [refuse] is set.
final class FakeReads implements ImportReads {
  FakeReads(this.book, {this.files});

  final FakeBook book;

  @override
  final ImportFiles? files;

  /// Whether the book refuses what is added.
  var refuse = false;

  /// The accounts and categories added with the entries.
  final added = <String>[];

  @override
  ImportBook importBook() => book;

  @override
  List<Account> get openAccounts => book.accounts;

  @override
  void Function() addAll(
    List<Entry> entries, {
    List<Account> accounts = const [],
    List<Category> categories = const [],
    List<Entry> marking = const [],
    void Function(int marked)? marked,
  }) {
    if (refuse) throw StateError('refused');
    book.entries.addAll(entries);
    added.addAll([for (final a in accounts) a.name]);
    added.addAll([for (final c in categories) c.name]);
    final before = <int, Entry>{};
    for (final e in marking) {
      final i = book.entries.indexWhere((x) => x.id == e.id);
      if (i < 0) continue;
      if (book.entries[i].mark != null) continue;
      before[i] = book.entries[i];
      book.entries[i] = e;
    }
    marked?.call(before.length);
    return () {
      book.entries.removeWhere(entries.contains);
      for (final MapEntry(key: i, value: e) in before.entries) {
        book.entries[i] = e;
      }
    };
  }
}

/// Files that read what [read] gives, or throw [readError]; saved into
/// [saved], or failing with [saveError], or cancelled when [cancel].
final class FakeFiles implements ImportFiles {
  FakeFiles({this.read, this.readError, this.saveError, this.cancel = false});

  final FileText? read;
  final Exception? readError;
  final Exception? saveError;
  final bool cancel;
  final saved = <(String, String)>[];

  @override
  Future<FileText?> readFile() async {
    if (readError case final error?) throw error;
    return read;
  }

  @override
  Future<bool> exportFile(String name, String text) async {
    if (saveError case final error?) throw error;
    if (cancel) return false;
    saved.add((name, text));
    return true;
  }
}

/// The shell's view of a book that never changes, its amounts hidden
/// when [hidden].
final class FakeView implements BookView {
  FakeView({this.hidden = false});

  final bool hidden;

  @override
  bool get amountsHidden => hidden;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A file too large to read, as the app's picker says it.
final class TooLarge implements Exception {
  const TooLarge(this.maxBytes);

  final int maxBytes;
}

/// The app's looks as a test gives them: [log] keeps what was asked and
/// recorded; [hasAccount], [account] and [day] are what the person
/// answers.
final class FakeLooks {
  final log = <String>[];

  /// The stack traces recorded with the errors, in order.
  final stacks = <StackTrace>[];
  var hasAccount = true;
  String? account;
  DateTime? day;

  /// What writing an export apart throws, when anything.
  Error? writeError;

  /// What reading an import apart throws, when anything.
  Error? readError;

  ImportLooks get looks => ImportLooks(
    ensureAccount: (context, book) async {
      log.add('ensure');
      return hasAccount;
    },
    pickAccount:
        (context, {required title, required selected, required among}) async {
          log.add('pick $title ${[for (final a in among) a.id].join(',')}');
          return account;
        },
    pickDate:
        (
          context, {
          required title,
          required selected,
          required latest,
          today,
        }) async {
          log.add('date $title');
          return day;
        },
    refusalShown: (context, command) {
      try {
        command();
        return true;
      } on StateError catch (error) {
        showNote(context, error.message);
        return false;
      }
    },
    problemNote: (what, error) => '$what：$error',
    record: (what, error, [stack]) {
      log.add('record $what');
      if (stack != null) stacks.add(stack);
    },
    entryMark: (book, entry) => (Glyph.tag, AppColors.accent),
    entryAmount: (entry, {currency = homeCode}) => '${entry.amount} $currency',
    entrySpoken: (entry, {currency = homeCode}) => 'spoken ${entry.amount}',
    entryTone: (entry) => const Color(0xFF000000),
    boardTooOld: 'too old',
    fileTooLarge: (error) => error is TooLarge ? error.maxBytes : null,
    readApart: (text) async {
      if (readError case final error?) throw error;
      return readCsvText(text);
    },
    readInvoicesApart: (read) async {
      if (readError case final error?) throw error;
      return readInvoiceText(read);
    },
    sliceDue: () =>
        () => false,
    writeApart: (export) async {
      if (writeError case final error?) throw error;
      return writeExport(export);
    },
  );
}
