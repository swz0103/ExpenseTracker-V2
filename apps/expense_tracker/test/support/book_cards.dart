import 'package:core/foundation_values.dart'
    show BusinessDate, BusinessDayAnswer;
import 'package:domain/credit_cards.dart' show CardBillStatus;
import 'package:expense_tracker/src/core/ledger/card_cycle.dart';
import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/services/statement_service.dart'
    as statements
    show entriesAfter, payByOf;
import 'package:ledger_accounts/billing.dart';
import 'package:ledger_cards/model/card_book.dart';

import 'book.dart';

/// A card's page's read of [book], a ledger put together part by part,
/// as the app's LedgerCards reads a whole one: the same services.
final class BookCards implements CardBook {
  const BookCards(this.book);

  final Book book;

  @override
  BillingPolicy get billing => const ScheduleBilling();

  @override
  DateTime get today => book.today;

  @override
  bool get amountsHidden => false;

  @override
  bool contains(String id) => book.accounts.contains(id);

  @override
  Account account(String id) => book.accounts.resolve(id);

  @override
  Category category(String name) => book.categories.byName(name);

  @override
  String get mainAccount => book.accounts.main;

  @override
  (DateTime, DateTime, DateTime) statement(Account card) =>
      book.statements.statement(card);

  @override
  int statementDue(Account card) => book.statements.statementDue(card);

  @override
  CardBillStatus billStatus(Account card) => book.statements.billStatus(card);

  @override
  BusinessDayAnswer<BusinessDate> payBy(DateTime due) =>
      statements.payByOf(due);

  @override
  List<Entry> unbilled(Account card) => book.statements.unbilled(card);

  @override
  List<Entry> instalmentsOn(Account card) =>
      book.statements.instalmentsOn(card);

  @override
  int billedPeriods(Entry e, DateTime at) =>
      book.statements.billedPeriods(e, at);

  @override
  int balance(String id) => book.balances.balance(id);

  @override
  int effect(Entry e, String id, {DateTime? at}) =>
      book.balances.effect(e, id, at: at);

  @override
  int nextBilled(Entry e) => book.balances.nextBilled(e);

  @override
  int stillToBill(Entry e) => book.balances.stillToBill(e);

  @override
  List<Entry> entriesAfter(String id, DateTime end) =>
      statements.entriesAfter(book.entries.ofAccount(id), end);

  @override
  Entry? byId(String id) => book.entries.byId(id);

  @override
  (DateTime, DateTime)? closeMoveRange(Account card, DateTime scheduled) =>
      card.closeMoveRange(scheduled);

  @override
  DateTime scheduledDay(Account card, DateTime scheduled) =>
      card.latestJoined(scheduled);

  @override
  void moveClose(String card, DateTime scheduled, DateTime closesOn) =>
      throw UnsupportedError('a book put together part by part');
}
