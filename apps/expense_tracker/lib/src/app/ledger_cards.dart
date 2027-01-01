import 'package:core/foundation_values.dart'
    show BusinessDate, BusinessDayAnswer;
import 'package:domain/credit_cards.dart' show CardBillStatus;
import 'package:ledger_cards/ledger_cards.dart';

import '../core/ledger/ledger.dart';
import '../core/ledger/services/statement_service.dart'
    as statements
    show entriesAfter, payByOf;

/// The book as a card's page reads it ([CardBook]), over the app's
/// [ledger]: its billing policy, its statements and balances, each the one
/// place that answer is decided, and its account commands for the one
/// change the page makes. Paying a statement and booking instalments go
/// through the composer, which writes through the ledger.
final class LedgerCards implements CardBook {
  const LedgerCards(this.ledger);

  final Ledger ledger;

  @override
  BillingPolicy get billing => ledger.billing;

  @override
  bool contains(String id) => ledger.accounts.contains(id);

  @override
  Account account(String id) => ledger.account(id);

  @override
  Category category(String name) => ledger.category(name);

  @override
  String get mainAccount => ledger.accounts.main;

  @override
  (DateTime, DateTime, DateTime) statement(Account card) =>
      ledger.statementService.statement(card);

  @override
  int statementDue(Account card) => ledger.statementService.statementDue(card);

  @override
  CardBillStatus billStatus(Account card) =>
      ledger.statementService.billStatus(card);

  @override
  BusinessDayAnswer<BusinessDate> payBy(DateTime due) =>
      statements.payByOf(due);

  @override
  List<Entry> unbilled(Account card) => ledger.statementService.unbilled(card);

  @override
  int openedSince(Account card) => ledger.statementService.openedSince(card);

  @override
  int spentSince(Account card) => ledger.statementService.spentSince(card);

  @override
  int notBilled(Account card) => ledger.statementService.notBilled(card);

  @override
  int overpaid(Account card) => ledger.statementService.overpaid(card);

  @override
  DateTime nextClose(Account card) => ledger.statementService.nextClose(card);

  @override
  List<Entry> instalmentsOn(Account card) =>
      ledger.statementService.instalmentsOn(card);

  @override
  int billedPeriods(Entry e, DateTime at) =>
      ledger.statementService.billedPeriods(e, at);

  @override
  int balance(String id) => ledger.balanceService.balance(id);

  @override
  int nextBilled(Entry e) => ledger.balanceService.nextBilled(e);

  @override
  int stillToBill(Entry e) => ledger.balanceService.stillToBill(e);

  @override
  List<Entry> entriesAfter(String id, DateTime end) =>
      // Exception to as-of-today: the card's sums take each through
      // countedOn.
      statements.entriesAfter(ledger.entries.ofAccount(id), end);

  @override
  Entry? byId(String id) => ledger.entries.byId(id);

  @override
  (DateTime, DateTime)? closeMoveRange(Account card, DateTime scheduled) =>
      card.closeMoveRange(scheduled);

  @override
  DateTime scheduledDay(Account card, DateTime scheduled) =>
      card.latestJoined(scheduled);

  @override
  void moveClose(String card, DateTime scheduled, DateTime closesOn) =>
      ledger.accountCommands.moveClose(card, scheduled, closesOn);

  @override
  bool operator ==(Object other) =>
      other is LedgerCards && identical(other.ledger, ledger);

  @override
  int get hashCode => identityHashCode(ledger);
}
