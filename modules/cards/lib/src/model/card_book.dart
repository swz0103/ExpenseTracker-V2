import 'package:core/foundation_values.dart'
    show BusinessDate, BusinessDayAnswer;
import 'package:domain/credit_cards.dart' show CardBillStatus;
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model.dart' show Account, Category;
import 'package:ledger_entries/model.dart' show Entry;

/// What a card's page reads of the book: a narrow read the app implements
/// over its own statements and balances, each the one place its answer is
/// decided, and the one change the page makes (moving a close). Paying a
/// statement and booking instalments are the composer's: the page only
/// hands it a draft. The day and whether amounts are hidden are the
/// page's `BookView`'s.
abstract interface class CardBook {
  /// How a card bills: its days, its statements and its instalments.
  BillingPolicy get billing;

  /// Whether the book holds the account [id].
  bool contains(String id);

  /// The account [id]; the book holds it ([contains]).
  Account account(String id);

  /// The category [name], or a stand-in when the book has none by it.
  Category category(String name);

  /// The account payments leave from.
  String get mainAccount;

  /// The last closed statement of [card]: its first and last day and when
  /// it must be paid.
  (DateTime, DateTime, DateTime) statement(Account card);

  /// What is still to pay on the last statement of [card].
  int statementDue(Account card);

  /// Where the last statement of [card] stands today.
  CardBillStatus billStatus(Account card);

  /// When a statement due on [due] can be paid by.
  BusinessDayAnswer<BusinessDate> payBy(DateTime due);

  /// Purchases on [card] since its last statement closed, and the refunds
  /// and rewards against them, that count today, newest first.
  List<Entry> unbilled(Account card);

  /// What [card] already owed when it was added that its last statement
  /// did not bill: on the next one, beside [unbilled].
  int openedSince(Account card);

  /// What [unbilled] and [openedSince] come to.
  int spentSince(Account card);

  /// What the next statement of [card] asks so far beside [statementDue]:
  /// [spentSince] and its instalments, less [overpaid].
  int notBilled(Account card);

  /// What was paid on [card] beyond what its last statement asked.
  int overpaid(Account card);

  /// The day the cycle of [card] under way closes, as it may have been
  /// moved.
  DateTime nextClose(Account card);

  /// Purchases on [card] still being paid in instalments.
  List<Entry> instalmentsOn(Account card);

  /// How many instalments of [e] have been billed by [at].
  int billedPeriods(Entry e, DateTime at);

  /// What the account [id] holds today.
  int balance(String id);

  /// What the next statement bills of [e].
  int nextBilled(Entry e);

  /// What is left to be billed of [e] after today.
  int stillToBill(Entry e);

  /// The entries of the account [id] dated after [end], in date order.
  List<Entry> entriesAfter(String id, DateTime end);

  /// The entry [id], if the book holds it.
  Entry? byId(String id);

  /// The first and last day the statement of [card] scheduled to close
  /// on [scheduled] may close on: a week either way at most, before its
  /// payment and strictly between the closes before and after it; null
  /// when it cannot be moved.
  (DateTime, DateTime)? closeMoveRange(Account card, DateTime scheduled);

  /// The day the bank schedules the statement of [card] scheduled to
  /// close on [scheduled]: itself, or for a statement joined across a
  /// change of billing days, its close on the new days.
  DateTime scheduledDay(Account card, DateTime scheduled);

  /// Moves the statement of [card] scheduled to close on [scheduled] to
  /// close on [closesOn]; throws the book's refusal when it cannot.
  void moveClose(String card, DateTime scheduled, DateTime closesOn);
}
