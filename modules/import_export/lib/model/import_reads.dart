import 'package:domain/data_exchange.dart' show FileText;
import 'package:ledger_accounts/model.dart' show Account, Category;
import 'package:ledger_entries/model.dart' show Entry;

import '../calc/import.dart' show Import;
import 'import_book.dart';

/// What 匯入與匯出 reads of a book besides what an import reads
/// ([ImportBook]), and the one change it makes ([ImportWrites]). The app
/// implements it over its ledger, as it does the reports module's reads;
/// a test, over a few lists (docs/adr/0013-models-take-what-they-use.md).
abstract interface class ImportReads implements ImportWrites {
  /// What an import reads of the book as it stands now: made anew for
  /// each read, as the entries lately deleted are walked once.
  ImportBook importBook();

  /// The accounts not archived, in their order: the ones an import may
  /// book to.
  List<Account> get openAccounts;

  /// Where files are read from and saved to; null where there is none,
  /// so only pasting is offered and an export is copied.
  ImportFiles? get files;
}

/// The one change an import makes to a book.
abstract interface class ImportWrites {
  /// Adds [entries], with the [accounts] and [categories] they bring, and
  /// puts each of [marking] in place of the entry of its id (an import's
  /// answer, review 88, R88-1), as one change; the call returned takes
  /// all of it back (D82). [marked] is told how many of [marking] were
  /// marked: one gone or marked meanwhile is not (review 97, R97-5).
  void Function() addAll(
    List<Entry> entries, {
    List<Account> accounts,
    List<Category> categories,
    List<Entry> marking,
    void Function(int marked)? marked,
  });
}

/// Files the person chooses: one read for an import, one saved for an
/// export.
abstract interface class ImportFiles {
  /// Lets the person choose a file and reads its text (UTF-8 or Big5),
  /// or says it cannot be read; null when they cancel.
  Future<FileText?> readFile();

  /// Saves [text] as a file named [name]; false when the person cancels.
  Future<bool> exportFile(String name, String text);
}

/// What takes an import back.
typedef ImportUndo = void Function();

/// Adds what [found] holds to [book], its new accounts and categories
/// with its entries, as one change; the call returned takes it back (D82).
/// [marked] is told how many purchases it marked (review 97, R97-5).
ImportUndo addImport(
  ImportWrites book,
  Import found, {
  void Function(int marked)? marked,
}) => book.addAll(
  found.entries,
  accounts: found.accounts,
  categories: found.categories,
  marking: found.marking,
  marked: marked,
);
