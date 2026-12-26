import 'package:ledger_recurring/ledger_recurring.dart';

import '../core/ledger/ledger.dart';

/// The recurring module's reads and changes ([RecurringBook]) over the
/// app's ledger: its items as the ledger keeps them, the recurring
/// service's matching of bookings, its NT$ at today's rate and its
/// bookings, so each number has one source; the changes are the
/// recurring commands'.
final class LedgerRecurring implements RecurringBook {
  const LedgerRecurring(this.ledger);

  final Ledger ledger;

  @override
  List<Recurring> get items => ledger.recurring.all;

  @override
  Map<DateTime, Entry> bookedDays(Recurring item) =>
      ledger.recurringService.bookedDays(item);

  @override
  Entry? byHand(Recurring item, DateTime day) =>
      ledger.recurringService.enteredByHand(item, day);

  @override
  int worth(Recurring item) => ledger.recurringService.worth(item);

  @override
  DateTime firstOpen(Recurring item) =>
      ledger.recurringService.firstOpenMonth(item);

  @override
  bool rated(Recurring item) => ledger.recurringService.rated(item);

  @override
  DateTime? nextDate(Recurring item) => ledger.recurringService.nextDate(item);

  @override
  List<Recurring> get due => ledger.recurringService.due;

  @override
  List<Recurring> get upcoming => ledger.recurringService.upcoming;

  @override
  Entry booking(Recurring item, {DateTime? day}) =>
      ledger.recurringService.booking(item, day: day);

  @override
  ({String name, String currency}) accountOf(String id) {
    final a = ledger.account(id);
    return (name: a.name, currency: a.currency);
  }

  @override
  String iconOf(String id) => ledger.category(id).icon;

  @override
  void skip(Recurring item, DateTime day) =>
      ledger.recurringCommands.skip(item, day);

  @override
  void unskip(Recurring item, DateTime day) =>
      ledger.recurringCommands.unskip(item, day);

  @override
  void resume(Recurring item) => ledger.recurringCommands.resume(item);
}
