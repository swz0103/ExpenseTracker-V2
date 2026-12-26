/// What a module's page is given: a narrow read of the book
/// ([BookView]), the few changes and app flows it may start
/// ([BookEdits]), and the way to other pages ([ShellNav]). The app
/// implements them over its ledger; a module never sees the ledger.
library;

import 'package:flutter/widgets.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show RecordIssue;

/// A page a module adds, by key, such as `loans.debts`.
extension type const PageKey(String value) implements Object {}

/// The parts of the book a page follows, so it is rebuilt when they
/// change and only then.
///
/// `budgets` is the budgets, which 預算管理 follows; `recurring` is the
/// recurring items, which 定期交易's pages follow; `captures` is what was
/// read from outside the book, which 通知匣 follows.
enum BookTopic {
  entries,
  accounts,
  categories,
  market,
  budgets,
  recurring,
  goals,
  captures,
}

/// An account as a module's page reads it: its [id], [name] and [kind],
/// the [currency] its balance counts the smallest unit of, and for a loan
/// the amount taken out ([principal]) and its terms, each null when not
/// given: the yearly [rate] in hundredths of a percent, the [months] it
/// runs and how it is paid back ([repay], the name the loans module
/// gives the way), the day of its first payment ([start]), the day its
/// terms last changed ([changedOn], review 76, 2) and the payments into
/// it booked by today: [paid] with their interest apart (review 69, 1),
/// [paidWhole] with none (review 76, 4); the periods the person said
/// were paid ([paidPeriods] on [paidAsOf], D144), the repayments that
/// say which period they paid ([marks]), and what the last prepayment
/// chose ([prepay], D145: the name the loans module gives the way, from
/// its day, with the payment kept).
final class BookAccount {
  const BookAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.currency,
    this.principal,
    this.rate,
    this.months,
    this.repay,
    this.start,
    this.changedOn,
    this.paid = const [],
    this.paidWhole = const [],
    this.paidPeriods,
    this.paidAsOf,
    this.marks = const [],
    this.unmarked = const [],
    this.prepay,
    this.dueDay,
  });

  final String id;
  final String name;
  final AccountKind kind;
  final String currency;
  final int? principal;
  final int? rate;
  final int? months;
  final String? repay;
  final DateTime? start;
  final DateTime? changedOn;
  final List<({DateTime day, int amount})> paid;
  final List<({DateTime day, int amount})> paidWhole;
  final int? paidPeriods;
  final DateTime? paidAsOf;
  final List<({DateTime day, int period})> marks;

  /// The repayments that say no period (review 82, 1): each its day and
  /// the principal it paid back.
  final List<({DateTime day, int amount, bool whole})> unmarked;
  final ({String kind, DateTime on, int? keep})? prepay;

  /// The day of the month a loan is paid on; null when none is kept.
  final int? dueDay;
}

/// What a module's page reads of the book.
abstract interface class BookView {
  /// Tells when [topics] of the book change.
  Listenable watch(Set<BookTopic> topics);

  /// The book's day today.
  DateTime get today;

  /// Whether amounts are written as dots (隱藏金額).
  bool get amountsHidden;

  /// The open accounts of [kind], in the book's order.
  List<BookAccount> openAccounts(AccountKind kind);

  /// Whether the book holds the account [id].
  bool contains(String id);

  /// The account [id]; the book holds it ([contains]).
  BookAccount account(String id);

  /// What the account [id] holds today, in its own currency.
  int balance(String id);

  /// What it holds once every entry dated ahead has come.
  int finalBalance(String id);

  /// What [account] is worth in the book's currency today.
  int worthOf(String account);

  /// The entries that name the account [id], newest first.
  List<Entry> entriesOf(String id);

  /// What [entry] put on the account [id], in that account's currency.
  int effect(Entry entry, String id);

  /// The entry [entry] is part of (a spending split with a sum paid for
  /// someone), or itself.
  Entry groupLead(Entry entry);

  /// The transfers a page opens the composer on.
  TransferDrafts get transferDrafts;
}

/// The changes a module's page may make, and the app's flows it may
/// start (an account's form, its settling and archiving, 對帳).
abstract interface class BookEdits {
  /// Gives the account [id] the name [name].
  void rename(String id, String name);

  /// Whether entries or recurring items outside the trash name [id].
  bool usedOutsideTrash(String id);

  /// How many deleted entries in the trash still name [id] (D78).
  int trashedNaming(String id);

  /// Empties from the trash the deleted entries that name [id].
  void discardTrashedNaming(String id);

  /// Takes away the account [id] when nothing names it; how to undo it,
  /// or null when it was not taken away.
  VoidCallback? removeAccount(String id);

  /// What the person is told of [issue].
  String explain(RecordIssue issue);

  /// Settles the [left] of the account [id] and archives it, as the
  /// account form does; true when archived.
  Future<bool> settleAndArchive(BuildContext context, String id, int left);

  /// Brings the archived account [id] back; how to undo it, or null when
  /// it was not archived.
  VoidCallback? unarchive(String id);

  /// Opens the form of a new loan.
  Future<void> addLoan(BuildContext context);

  /// Opens the form of the loan [id]; true when it was deleted or
  /// archived there.
  Future<bool> editLoan(BuildContext context, String id);

  /// Opens 對帳 for the account [id].
  Future<void> reconcile(BuildContext context, String id);
}

/// What a module's page may ask of the app frame.
abstract interface class ShellNav {
  /// Returns from the page.
  void back();

  /// Opens the module page [page], on the record [id] when it shows one.
  void open(PageKey page, {String? id});

  /// Opens the composer for a new entry of [type], filled in from
  /// [draft].
  Future<void> compose({required EntryType type, Entry? draft});

  /// Shows an entry's details, with delete and edit.
  void showEntry(Entry entry);

  /// Hands a file made on the page, such as a report as a picture, to
  /// the person to keep outside the app; false when they cancel. Null
  /// where the phone cannot save files (the preview).
  Future<bool> Function(String name, List<int> bytes)? get saveFile;
}

/// What a module's page is built from: the book, its changes, the frame,
/// and the [id] of the record it shows, if any.
final class PageContext {
  const PageContext({
    required this.book,
    required this.edits,
    required this.nav,
    this.id,
  });

  final BookView book;
  final BookEdits edits;
  final ShellNav nav;
  final String? id;
}

/// What a module's button on 更多 is built from: the book, and how to
/// open the page it leads to.
final class MoreContext {
  const MoreContext({required this.book, required this.open});

  final BookView book;
  final void Function(PageKey page) open;
}
