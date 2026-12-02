import 'package:ledger_recurring/model/recurring_reads.dart';

import '../../../core/ledger/ledger.dart';

/// The recurring module's reads ([RecurringReads]) over the app's
/// ledger: its items as the ledger keeps them, and the recurring service's
/// matching of bookings and its NT$ at today's rate, so each number has
/// one source.
final class LedgerRecurring implements RecurringReads {
  const LedgerRecurring(this.ledger);

  final Ledger ledger;

  @override
  List<Recurring> get items => ledger.recurring.all;

  @override
  Map<DateTime, Entry> bookedDays(Recurring item) =>
      ledger.recurringService.bookedDays(item);

  @override
  int worth(Recurring item) => ledger.recurringService.worth(item);

  @override
  bool rated(Recurring item) => ledger.recurringService.rated(item);
}
