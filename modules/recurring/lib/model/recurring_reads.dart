import 'package:ledger_entries/model.dart' show Entry;

import 'recurring.dart';

/// What the recurring module reads of a book: its items, the bookings
/// that settle their days and what each is worth in NT$. The app
/// implements it over its ledger (the recurring service matches the
/// bookings and converts at today's rate, one number one source); a
/// test, over a few lists (docs/adr/0013-models-take-what-they-use.md).
abstract interface class RecurringReads {
  /// Every item, in the order the book keeps them.
  List<Recurring> get items;

  /// The entry booked for each of [item]'s days that has one.
  Map<DateTime, Entry> bookedDays(Recurring item);

  /// What one booking of [item] is worth in NT$ at today's rate; 0 for
  /// an item kept in a currency with no rate yet ([rated]).
  int worth(Recurring item);

  /// Whether [item] can be counted in NT$: kept in NT$, or in a currency
  /// with a rate.
  bool rated(Recurring item);
}
