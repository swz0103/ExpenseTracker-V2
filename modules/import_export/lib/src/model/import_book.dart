import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart' show AmountProblem;
import 'package:ledger_accounts/model.dart' show Account, Category;
import 'package:ledger_entries/model.dart' show Entry;
import 'package:ledger_entries/rules.dart' show RecordIssue;

import '../calc/invoices.dart' show hasInvoice;

/// The parts of the book an import reads: what is there already, to
/// leave out what it holds and to add what it lacks, new ids, and how the
/// book's own rules are said (docs/architecture.md).
/// The app implements it over its ledger, as it does the reports
/// module's reads; a test, over a few lists.
abstract interface class ImportBook {
  /// The book's today: a day read later than an entry may be dated on it
  /// is refused.
  DateTime get today;

  /// A new id for an entry or an account read.
  String newId();

  /// Every account of the book, archived ones too.
  List<Account> get accounts;

  /// The account [id]; one the book has not is never asked for.
  Account account(String id);

  /// Whether the book has the account [id].
  bool holdsAccount(String id);

  /// Every category of the book, in its order.
  List<Category> get categories;

  /// The category [name]; one with no id when the book has none of it.
  Category categoryNamed(String name);

  /// Whether a category may be called [name]: not one the book keeps
  /// for itself.
  bool isCategoryNameFree(String name);

  /// The categories offered for income or spending.
  List<Category> categoriesFor({required bool income});

  /// The entry [id], if the book has it.
  Entry? entry(String id);

  /// Every entry, in the order written, not by day (as of any day).
  List<Entry> get entries;

  /// Each month's entries in [inMonth] order, the newest month first:
  /// lists never changed once handed out, so holding them is a snapshot
  /// of the book that costs a list a month, not one an entry.
  Iterable<List<Entry>> get newestMonths;

  /// The entries of [group].
  List<Entry> inGroup(String group);

  /// The entries of the month of [year] and [month].
  List<Entry> inMonth(int year, int month);

  /// The refunds of the entry [id].
  List<Entry> refundsOf(String id);

  /// What of [original] is left to refund.
  int refundable(Entry original);

  /// The latest entry at [shop], if any.
  Entry? lastAt(String shop);

  /// The category [shop] was last spent under, if any.
  String? categoryAt(String shop);

  /// Why the book would refuse [entry] as typed in, or null: [holdings]
  /// checks the shares it takes, [opening] the accounts it adds, and
  /// [refunding] what is left of the spending it refunds.
  RecordIssue? validate(
    Entry entry, {
    required bool holdings,
    Iterable<Account> opening = const [],
    ({Entry original, int left})? refunding,
  });

  /// A run of trades checked one after another against the book.
  TradeCheck tradeRun();

  /// How the rate of [currency] for [day] was found, if one was.
  FoundOn? rateFoundOn(String currency, DateTime day);

  /// [amount] of [currency] in NT\$ at the buying rate of [day].
  int? toHomeOn(int amount, String currency, DateTime day);

  /// Whether the book has the recurring item [id].
  bool holdsRecurring(String id);

  /// Whether an entry of the id given was deleted lately: that id is not
  /// given to an entry read, so putting it back never meets another of
  /// that id.
  bool inTrash(String id);

  /// Whether an entry deleted lately was of the group given: that group
  /// is not given to an entry read, so putting it back never joins it.
  bool groupInTrash(String group);

  /// Whether its amounts are hidden: why a line is left out then names
  /// none the book holds.
  bool get amountsHidden;

  /// What the book says of [issue], as a form says it.
  String explain(RecordIssue issue);

  /// What the book says of an amount not read for [problem].
  String amountProblem(AmountProblem problem);
}

/// Trades checked in turn: whether [holds] the shares [Entry] takes, by
/// the book and those [add]ed before it.
abstract interface class TradeCheck {
  bool holds(Entry entry);
  void add(Entry entry);
}

/// What an import reads of a book besides its entries.
extension ImportBookInvoices on ImportBook {
  /// Whether the invoice [number] of [day] is in the book already, by
  /// its number or as an invoice entry of that day, [shop] and [amount]
  /// ([hasInvoice]).
  bool holdsInvoice(
    DateTime day,
    String number, {
    required String shop,
    required int amount,
  }) => hasInvoice(inMonth, day, number, shop: shop, amount: amount);
}
