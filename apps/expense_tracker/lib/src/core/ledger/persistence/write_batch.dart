import '../models/models.dart';

/// The kinds of record a [WriteBatch] carries, each kept by its own key: an
/// account, entry, category, recurring item, savings goal or capture by id, a
/// budget by what it covers, a deleted entry and a receipt by the entry's
/// id.
enum Collection {
  account,
  category,
  entry,
  budget,
  recurring,
  trash,
  receipt,

  /// A savings goal, by id: a shelf no version before 0.23 reads, which
  /// keeps its rows aside and carries them in its backups (ADR-0017).
  goal,

  /// A purchase read from outside the book (自動帶入), by its id: a shelf
  /// of its own, as [goal].
  capture,
}

/// The records one change of the ledger put in place, and those it
/// took away.
final class WriteBatch {
  WriteBatch({
    this.accounts = const [],
    this.categories = const [],
    this.entries = const [],
    this.budgets = const [],
    this.recurring = const [],
    this.trash = const [],
    this.receipts = const {},
    this.dropped = const [],
    this.drafts = const {},
    this.putBack = false,
    this.loans = const {},
    this.broker,
    this.seenFixes = const [],
    this.stockNames,
    this.goals = const [],
    this.captures = const [],
  });

  /// The broker's terms the book keeps (D146), when changed: kept on the
  /// settings shelf like the records, and carried by a backup.
  final BrokerSettings? broker;

  /// The book step's fixes the person said 看過了 of (D161): kept seen in
  /// the settings shelf's row of fixes, and carried by a backup.
  final List<AutoFix> seenFixes;

  /// The short names given to stocks (改簡稱), all of them, when changed:
  /// kept on the settings shelf, and carried by a backup.
  final Map<String, String>? stockNames;

  /// The terms of the loans among [accounts], by account id: written with
  /// the account they belong to (D142). The ledger fills them in as it
  /// queues a batch ([withLoans]).
  final Map<String, LoanTerms> loans;

  /// This batch with [loanOf]'s terms for each of its [accounts].
  WriteBatch withLoans(LoanTerms? Function(String id) loanOf) =>
      accounts.isEmpty
      ? this
      : WriteBatch(
          accounts: accounts,
          categories: categories,
          entries: entries,
          budgets: budgets,
          recurring: recurring,
          trash: trash,
          receipts: receipts,
          dropped: dropped,
          drafts: drafts,
          putBack: putBack,
          broker: broker,
          seenFixes: seenFixes,
          stockNames: stockNames,
          goals: goals,
          captures: captures,
          loans: {for (final a in accounts) a.id: ?loanOf(a.id)},
        );

  /// Whether the change is an undo putting back what one just before took
  /// away (D82): each record it keeps that was taken away this run goes
  /// back to the place it stood in the order kept, so it stands there
  /// still once the book is opened again (D119). Anything else taken away
  /// and kept anew comes last.
  final bool putBack;

  final List<Account> accounts;
  final List<Category> categories;
  final List<Entry> entries;
  final List<Budget> budgets;
  final List<Recurring> recurring;
  final List<Goal> goals;
  final List<Capture> captures;
  final List<Trashed> trash;

  /// Each entry's receipt photo, by entry id; null takes it away.
  final Map<String, String?> receipts;

  /// Records taken away, by collection and key.
  final List<(Collection, String)> dropped;

  /// Forms put aside in the composer, as JSON by tab; null clears one.
  /// Kept like the records, but not a change of the book.
  final Map<String, String?> drafts;

  /// Only drafts: nothing a backup need be taken for.
  bool get onlyDrafts =>
      drafts.isNotEmpty &&
      accounts.isEmpty &&
      categories.isEmpty &&
      entries.isEmpty &&
      budgets.isEmpty &&
      recurring.isEmpty &&
      goals.isEmpty &&
      captures.isEmpty &&
      trash.isEmpty &&
      receipts.isEmpty &&
      broker == null &&
      seenFixes.isEmpty &&
      stockNames == null &&
      dropped.isEmpty;

  bool get isEmpty =>
      accounts.isEmpty &&
      categories.isEmpty &&
      entries.isEmpty &&
      budgets.isEmpty &&
      recurring.isEmpty &&
      goals.isEmpty &&
      captures.isEmpty &&
      trash.isEmpty &&
      receipts.isEmpty &&
      dropped.isEmpty &&
      broker == null &&
      seenFixes.isEmpty &&
      stockNames == null &&
      drafts.isEmpty;
}
